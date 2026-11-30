#!/usr/bin/env python3
"""#225 decision-model benchmark runner for GnomeForest.

Reads prompts captured by tools/decision_bench/capture_prompts.gd (no inference needed to capture) and
scores one backend at a time against them. Standard library plus `requests` only; the optional
`decide_gguf` backend imports Decider's own code and reports missing packages instead of installing them.

    python tools/decision_bench/run_bench.py --dry-run                  # validate prompts + request formats, loads nothing
    python tools/decision_bench/run_bench.py --backend llama_logprob_decider --server http://127.0.0.1:11440 --run-name decider-q8
    python tools/decision_bench/run_bench.py --help

Backends
  llama_logprob_decider  llama-server /completion, lettered options, one-token logprob readout, Decider-style plain prompt, T=2.465
  llama_logprob_jeff     same readout, Jeff-style "live-last" prompt layout, T=1.012 (Zeph GGUF: readout is the output head)
  llama_logprob_chat     generic instruct model: chat template, lettered options, read the first token's logprobs
  llama_json_enum        llama-server /v1/chat/completions with a JSON-schema enum of the offered option ids
  llama_gbnf             llama-server /completion with a GBNF grammar that only allows the offered ids
  decide_gguf            Decider's own decide_gguf.py (llama-cpp-python in this process, no server)
  qwen3_baseline         the game's own request (system prompt + JSON context, json_object) to Ollama's Qwen3 4B

The llama_logprob_decider / _jeff prompts are APPROXIMATIONS of the real Decider and Jeff prompt builders
(decider.prompt, jeff package), which are not installed. Use decide_gguf for the exact Decider readout.
Never run a backend while the GPU is busy (the runner refuses unless --force).
"""
from __future__ import annotations

import argparse
import importlib
import json
import math
import random
import shutil
import statistics
import subprocess
import sys
import threading
import time
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
BENCH_DIR = REPO / ".development" / "decision-bench"
MODEL_ROOT = Path(r"F:\GnomeWorld\models\decision")
DECIDE_DIR = MODEL_ROOT / "Mapika_decider-2b-GGUF"
STATUS_HEADER = "draft gold for Kevin to review"

# Calibration temperatures from the model cards / configs (divide logprobs by T before the softmax).
TEMPERATURE = {"llama_logprob_decider": 2.465, "llama_logprob_jeff": 1.0121, "llama_logprob_chat": 1.0}

BACKENDS = ["llama_logprob_decider", "llama_logprob_jeff", "llama_logprob_chat", "llama_json_enum",
            "llama_gbnf", "decide_gguf", "qwen3_baseline"]

# Suggested model files for each backend, in the order to try them (see docs/knowledge/decision-model-research.md).
MODEL_FILES = {
    "decider_q8": MODEL_ROOT / "Mapika_decider-2b-GGUF" / "decider-2b-v12-Q8_0.gguf",
    "decider_q4": MODEL_ROOT / "Mapika_decider-2b-GGUF" / "decider-2b-v12-Q4_K_M.gguf",
    "jeff_zeph_bf16": MODEL_ROOT / "ZephClick_jeff" / "jeff-0.8b-bf16.gguf",
    "jeff_zeph_q8": MODEL_ROOT / "ZephClick_jeff" / "jeff-0.8b-q8_0.gguf",
    "qwen35_2b_q4": MODEL_ROOT / "unsloth_Qwen3.5-2B-GGUF" / "Qwen3.5-2B-Q4_K_M.gguf",
    "lfm25_q4": MODEL_ROOT / "LiquidAI_LFM2.5-1.2B-Instruct-GGUF" / "LFM2.5-1.2B-Instruct-Q4_K_M.gguf",
}

SYSTEM_SHORT = ("You choose the next activity for a resident of a cozy forest grove. Pick the single best "
                "option for the resident's character, needs, time and weather.")


# --------------------------------------------------------------------------- data


def load_prompts(path: Path) -> list[dict]:
    records = []
    with path.open(encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            line = line.strip()
            if line:
                try:
                    records.append(json.loads(line))
                except json.JSONDecodeError as error:
                    raise SystemExit(f"{path}:{number}: bad JSON: {error}")
    return records


def option_codes(count: int) -> list[str]:
    """A..Z, then AA, AB, ... (the single-token answer codes Jeff uses; fine for Decider up to 26 and beyond)."""
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    codes = list(letters)
    for first in letters:
        for second in letters:
            codes.append(first + second)
    return codes[:count]


def option_line(option: dict, code: str | None = None) -> str:
    text = option["label"]
    if option.get("target"):
        text += f" (at: {option['target']})"
    if option.get("detail"):
        text += f" - {option['detail']}"
    return f"{code}. {text}" if code else f"- {option['id']}: {text}"


def estimate_tokens(text: str) -> int:
    return math.ceil(len(text) / 3.6)


# --------------------------------------------------------------------------- prompt builders


def build_lettered_prompt(rec: dict, layout: str, template: str) -> tuple[str, list[str]]:
    """Returns (prompt text, codes in option order)."""
    options = rec["options"]
    codes = option_codes(len(options))
    lines = [option_line(o, c) for o, c in zip(options, codes)]
    instruction = (f"{SYSTEM_SHORT} Answer with the letter code of the best option only.")
    if layout == "live_last":
        # Fixed instructions and options first, the changing state last (prompt prefix can be cached).
        body = (f"{instruction}\n\n{rec['question']}\nOptions:\n" + "\n".join(lines)
                + f"\n\nSituation:\n{rec['state']}\n\nAnswer:\n")
    else:
        body = (f"{rec['state']}\n\n{rec['question']}\nOptions:\n" + "\n".join(lines)
                + f"\n\n{instruction}\nAnswer:\n")
    return apply_template(body, instruction, template), codes


def apply_template(body: str, instruction: str, template: str) -> str:
    if template == "none":
        return body
    if template in ("chatml", "chatml_nothink"):
        think = "<think>\n\n</think>\n\n" if template == "chatml_nothink" else ""
        return f"<|im_start|>system\n{instruction}<|im_end|>\n<|im_start|>user\n{body}<|im_end|>\n<|im_start|>assistant\n{think}"
    if template == "lfm":
        return f"<|startoftext|><|im_start|>system\n{instruction}<|im_end|>\n<|im_start|>user\n{body}<|im_end|>\n<|im_start|>assistant\n"
    raise ValueError(f"unknown template {template}")


def default_template(backend: str) -> str:
    return {"llama_logprob_decider": "none", "llama_logprob_jeff": "none", "llama_logprob_chat": "chatml_nothink"}[backend]


def default_layout(backend: str) -> str:
    return "live_last" if backend == "llama_logprob_jeff" else "state_first"


def build_id_prompt(rec: dict) -> str:
    lines = [option_line(o) for o in rec["options"]]
    return (f"{rec['state']}\n\n{rec['question']}\nOffered options (use the exact id):\n" + "\n".join(lines)
            + '\n\nReply with JSON like {"action": "<id>"}.')


def logprob_payload(rec: dict, args, backend: str) -> tuple[dict, list[str]]:
    prompt, codes = build_lettered_prompt(rec, args.layout or default_layout(backend),
                                          args.template or default_template(backend))
    payload = {"prompt": prompt, "n_predict": 1, "n_probs": max(64, len(codes) + 16), "temperature": 0.0,
               "cache_prompt": bool(args.cache_prompt), "stream": False, "return_tokens": False}
    return payload, codes


def json_enum_payload(rec: dict, args) -> dict:
    ids = [o["id"] for o in rec["options"]]
    schema = {"type": "object", "properties": {"action": {"type": "string", "enum": ids}},
              "required": ["action"], "additionalProperties": False}
    return {"model": args.model or "local",
            "messages": [{"role": "system", "content": SYSTEM_SHORT},
                         {"role": "user", "content": build_id_prompt(rec)}],
            "response_format": {"type": "json_schema", "json_schema": {"name": "decision", "strict": True, "schema": schema}},
            "max_tokens": 48, "temperature": 0.0, "stream": False, "cache_prompt": bool(args.cache_prompt),
            "chat_template_kwargs": {"enable_thinking": False}}


def gbnf_for(ids: list[str]) -> str:
    def quote(text: str) -> str:
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'
    alternatives = " | ".join(quote(i) for i in ids)
    return f'root ::= "{{\\"action\\": \\"" id "\\"}}"\nid ::= {alternatives}\n'


def gbnf_payload(rec: dict, args) -> dict:
    ids = [o["id"] for o in rec["options"]]
    template = args.template or "chatml_nothink"
    prompt = apply_template(build_id_prompt(rec), SYSTEM_SHORT, template)
    return {"prompt": prompt, "grammar": gbnf_for(ids), "n_predict": 48, "temperature": 0.0,
            "cache_prompt": bool(args.cache_prompt), "stream": False}


def baseline_payload(rec: dict, args, system_text: str) -> dict:
    resident_id = rec["resident"]
    instruction = system_text + f"\nReturn one entry for every input resident in this order: {resident_id}."
    return {"model": args.model or "qwen3:4b-instruct-2507-q4_K_M",
            "messages": [{"role": "system", "content": instruction}, {"role": "user", "content": rec["game_user"]}],
            "max_completion_tokens": 160, "stream": False, "temperature": 0.95, "presence_penalty": 0.9,
            "frequency_penalty": 0.6, "seed": 225, "response_format": {"type": "json_object"}}


def decide_args(rec: dict) -> tuple[str, list[dict], list[str]]:
    """Context string, questions, and the option id per label (labels must be unique strings)."""
    labels, seen = [], set()
    for option in rec["options"]:
        label = option_line(option).split(": ", 1)[1]
        while label in seen:
            label += "'"
        seen.add(label)
        labels.append(label)
    return rec["state"], [{"question": rec["question"], "options": labels}], labels


# --------------------------------------------------------------------------- response parsing


def parse_logprobs(response: dict) -> dict[str, float]:
    """token text (stripped) -> logprob, tolerant of several llama-server response shapes."""
    found: dict[str, float] = {}

    def add(token: str, logprob: float) -> None:
        key = token.strip()
        if key and (key not in found or logprob > found[key]):
            found[key] = max(found.get(key, -1e30), logprob)

    for entry in response.get("completion_probabilities", []) or []:
        for item in entry.get("top_logprobs") or []:
            add(item.get("token", ""), float(item.get("logprob", -1e30)))
        for item in entry.get("probs") or []:  # older server format
            prob = float(item.get("prob", 0.0))
            add(item.get("tok_str", ""), math.log(prob) if prob > 0 else -1e30)
        if "token" in entry and "logprob" in entry:
            add(entry["token"], float(entry["logprob"]))
    for choice in response.get("choices", []) or []:  # OpenAI-style logprobs
        for item in ((choice.get("logprobs") or {}).get("content") or [{}])[0].get("top_logprobs", []) or []:
            add(item.get("token", ""), float(item.get("logprob", -1e30)))
    return found


def softmax(scores: list[float]) -> list[float]:
    top = max(scores)
    exps = [math.exp(s - top) for s in scores]
    total = sum(exps)
    return [e / total for e in exps]


def score_codes(logprobs: dict[str, float], codes: list[str], temperature: float) -> tuple[list[float], int]:
    scores = [logprobs.get(code, -1e9) for code in codes]
    covered = sum(1 for code in codes if code in logprobs)
    return softmax([s / temperature for s in scores]), covered


def parse_action(text: str, resident_id: str | None = None) -> str | None:
    text = text.strip()
    if text.startswith("```"):
        text = text.strip("`").split("\n", 1)[-1].rsplit("```", 1)[0]
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        return None
    if isinstance(data, dict) and resident_id and isinstance(data.get(resident_id), dict):
        data = data[resident_id]
    if isinstance(data, dict):
        if isinstance(data.get("action"), str):
            return data["action"]
        for value in data.values():  # {resident_id: {action: ...}} with a different key
            if isinstance(value, dict) and isinstance(value.get("action"), str):
                return value["action"]
    return None


# --------------------------------------------------------------------------- GPU helpers


def nvidia_query(fields: str) -> list[int] | None:
    exe = shutil.which("nvidia-smi")
    if not exe:
        return None
    try:
        out = subprocess.run([exe, f"--query-gpu={fields}", "--format=csv,noheader,nounits"], capture_output=True,
                             text=True, timeout=10, check=True).stdout.strip().splitlines()[0]
        return [int(float(v)) for v in out.split(",")]
    except Exception:  # noqa: BLE001 - optional metric
        return None


class VramSampler:
    def __init__(self) -> None:
        self.base = (nvidia_query("memory.used") or [None])[0]
        self.peak = self.base
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._loop, daemon=True)

    def _loop(self) -> None:
        while not self._stop.wait(0.25):
            used = (nvidia_query("memory.used") or [None])[0]
            if used is not None and (self.peak is None or used > self.peak):
                self.peak = used

    def __enter__(self):
        if self.base is not None:
            self._thread.start()
        return self

    def __exit__(self, *exc) -> None:
        self._stop.set()

    def report(self) -> dict:
        if self.base is None:
            return {"vram_mib_available": False}
        return {"vram_mib_available": True, "vram_base_mib": self.base, "vram_peak_mib": self.peak,
                "vram_peak_delta_mib": (self.peak or 0) - self.base}


def gpu_is_busy(max_used_mib: int, max_util: int) -> str | None:
    stats = nvidia_query("memory.used,utilization.gpu")
    if stats is None:
        return None
    if stats[0] > max_used_mib or stats[1] > max_util:
        return f"GPU in use ({stats[0]} MiB used, {stats[1]}% util)"
    return None


# --------------------------------------------------------------------------- backends (live)


class Result:
    def __init__(self, rec: dict) -> None:
        self.rec = rec
        self.choice: str | None = None
        self.probs: list[float] | None = None
        self.latency_ms = 0.0
        self.error = ""
        self.covered = None
        self.raw = ""


def http_post(url: str, payload: dict, timeout: float) -> tuple[dict, float]:
    import requests  # imported lazily so --dry-run works without it
    started = time.perf_counter()
    response = requests.post(url, json=payload, timeout=timeout)
    elapsed = (time.perf_counter() - started) * 1000.0
    response.raise_for_status()
    return response.json(), elapsed


_CODE_IDS: dict[tuple[str, str], int | None] = {}


def code_token_ids(server: str, codes: list[str], timeout: float) -> list[int]:
    """Token id of each answer code (cached). Used to bias the codes into the server's top-N list."""
    import requests
    ids = []
    for code in codes:
        key = (server, code)
        if key not in _CODE_IDS:
            tokens = requests.post(server.rstrip("/") + "/tokenize", json={"content": code, "add_special": False},
                                   timeout=timeout).json().get("tokens", [])
            _CODE_IDS[key] = tokens[0] if len(tokens) == 1 else None
        if _CODE_IDS[key] is not None:
            ids.append(_CODE_IDS[key])
    return ids


def run_record(backend: str, rec: dict, args, context: dict) -> Result:
    result = Result(rec)
    ids = [o["id"] for o in rec["options"]]
    try:
        if backend in TEMPERATURE:
            payload, codes = logprob_payload(rec, args, backend)
            bias = args.bias_codes == "on" or (args.bias_codes == "auto" and backend == "llama_logprob_jeff")
            if bias:
                # Jeff's readout head is zero except at the code rows, so a negative code logit sits below
                # ~150k zero-logit tokens and would never reach the top-N list. An equal bias on every offered
                # code keeps their relative scores and pulls them into the list.
                payload["logit_bias"] = [[i, 20.0] for i in code_token_ids(args.server, codes, args.timeout)]
            data, result.latency_ms = http_post(args.server.rstrip("/") + "/completion", payload, args.timeout)
            logprobs = parse_logprobs(data)
            result.probs, result.covered = score_codes(logprobs, codes, args.temperature or TEMPERATURE[backend])
            if result.covered == 0:
                result.error = "no option code found in the returned token logprobs"
            else:
                best = max(range(len(codes)), key=lambda i: result.probs[i])
                result.choice = ids[best]
            result.raw = data.get("content", "")
        elif backend == "llama_json_enum":
            data, result.latency_ms = http_post(args.server.rstrip("/") + "/v1/chat/completions",
                                                json_enum_payload(rec, args), args.timeout)
            result.raw = data["choices"][0]["message"]["content"]
            result.choice = parse_action(result.raw)
        elif backend == "llama_gbnf":
            data, result.latency_ms = http_post(args.server.rstrip("/") + "/completion", gbnf_payload(rec, args), args.timeout)
            result.raw = data.get("content", "")
            result.choice = parse_action(result.raw)
        elif backend == "qwen3_baseline":
            data, result.latency_ms = http_post(args.server, baseline_payload(rec, args, context["system"]), args.timeout)
            result.raw = data["choices"][0]["message"]["content"]
            result.choice = parse_action(result.raw, rec["resident"])
        elif backend == "decide_gguf":
            state, questions, labels = decide_args(rec)
            started = time.perf_counter()
            answer = context["decider"].decide(state, questions)[0]
            result.latency_ms = (time.perf_counter() - started) * 1000.0
            result.probs = [answer["probs"][label] for label in labels]
            result.choice = ids[labels.index(answer["choice"])]
        else:
            raise ValueError(backend)
    except Exception as error:  # noqa: BLE001 - a failed request is a data point, not a crash
        result.error = f"{type(error).__name__}: {error}"
    return result


# --------------------------------------------------------------------------- metrics


def entropy_bits(values: list[float]) -> float:
    return -sum(p * math.log2(p) for p in values if p > 0)


def percentile(values: list[float], fraction: float) -> float:
    if not values:
        return None  # type: ignore[return-value]
    ordered = sorted(values)
    index = min(len(ordered) - 1, max(0, math.ceil(fraction * len(ordered)) - 1))
    return ordered[index]


def summarize(results: list[Result], backend: str, extra: dict, control: dict[str, str]) -> dict:
    answered = [r for r in results if r.choice is not None]
    invalid = 0
    for r in answered:
        options = {o["id"]: o for o in r.rec["options"]}
        if r.choice not in options or not options[r.choice]["valid"]:
            invalid += 1
    gold = [r for r in results if r.rec.get("gold")]
    gold_hits = sum(1 for r in gold if r.choice in r.rec["gold"]["expected"])
    latencies = [r.latency_ms for r in results if not r.error]
    prob_entropy = [entropy_bits(r.probs) / max(1e-9, math.log2(len(r.probs))) for r in results
                    if r.probs and len(r.probs) > 1]
    chosen_ids = Counter(r.choice for r in answered)
    positions = Counter(next((i for i, o in enumerate(r.rec["options"]) if o["id"] == r.choice), -1) for r in answered)
    total = len(results)
    summary = {
        "backend": backend, "prompts": total, "answered": len(answered),
        "errors": sum(1 for r in results if r.error),
        "no_answer_rate": 1 - len(answered) / total if total else None,
        "invalid_proposal_rate": invalid / len(answered) if answered else None,
        "invalid_rate_over_all_prompts": (invalid + total - len(answered)) / total if total else None,
        "gold_prompts": len(gold), "gold_agreement": gold_hits / len(gold) if gold else None,
        "gold_status": STATUS_HEADER,
        "latency_ms_p50": percentile(latencies, 0.5), "latency_ms_p95": percentile(latencies, 0.95),
        "latency_ms_mean": statistics.fmean(latencies) if latencies else None,
        "mean_normalized_prob_entropy": statistics.fmean(prob_entropy) if prob_entropy else None,
        "chosen_id_entropy_bits": entropy_bits([c / len(answered) for c in chosen_ids.values()]) if answered else None,
        "chosen_position_entropy_bits": entropy_bits([c / len(answered) for c in positions.values()]) if answered else None,
        "top_chosen_ids": chosen_ids.most_common(5),
    }
    if control:
        both = [r for r in answered if r.rec["id"] in control]
        summary["agreement_with_control"] = (sum(1 for r in both if r.choice == control[r.rec["id"]]) / len(both)) if both else None
        summary["control_overlap"] = len(both)
    covered = [r.covered / len(r.rec["options"]) for r in results if r.covered is not None]
    if covered:
        summary["readout_coverage_mean"] = statistics.fmean(covered)
    summary.update(extra)
    return summary


def load_control(path: str | None) -> dict[str, str]:
    if not path:
        return {}
    control = {}
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        if line.strip():
            row = json.loads(line)
            if row.get("choice"):
                control[row["id"]] = row["choice"]
    return control


# --------------------------------------------------------------------------- self test


def self_test() -> int:
    """Parser and scoring checks against canned server responses. No network, no model."""
    response = {"content": "A", "completion_probabilities": [{"token": "A", "logprob": -0.2, "top_logprobs": [
        {"token": "A", "logprob": -0.2}, {"token": " B", "logprob": -2.0}, {"token": "B", "logprob": -3.0}]}]}
    logprobs = parse_logprobs(response)
    assert logprobs == {"A": -0.2, "B": -2.0}, logprobs
    probs, covered = score_codes(logprobs, ["A", "B", "C"], 1.0)
    assert covered == 2 and probs[0] > 0.8 and probs[2] < 1e-6, (probs, covered)
    assert parse_action('{"himp":{"action":"rest","thought":"x"}}', "himp") == "rest"
    assert parse_action('```json\n{"action":"rest"}\n```') == "rest"
    assert parse_action("not json") is None
    assert gbnf_for(["a.b", "c"]).splitlines()[1] == 'id ::= "a.b" | "c"'
    assert option_codes(28)[26:] == ["AA", "AB"]
    assert abs(entropy_bits([0.5, 0.5]) - 1.0) < 1e-9
    assert percentile([1, 2, 3, 4], 0.5) == 2 and percentile([1, 2, 3, 4], 0.95) == 4
    print("self-test OK")
    return 0


# --------------------------------------------------------------------------- dry run


def check_record(rec: dict, problems: list[str]) -> None:
    where = rec.get("id", "?")
    for key in ("id", "kind", "resident", "state", "question", "options", "valid_ids", "game_user"):
        if key not in rec:
            problems.append(f"{where}: missing field {key}")
            return
    ids = [o["id"] for o in rec["options"]]
    if len(set(ids)) != len(ids):
        problems.append(f"{where}: duplicate option ids")
    if len(ids) < 2:
        problems.append(f"{where}: fewer than 2 options")
    if len(ids) > 30:
        problems.append(f"{where}: more than 30 options")
    if sorted(rec["valid_ids"]) != sorted(o["id"] for o in rec["options"] if o["valid"]):
        problems.append(f"{where}: valid_ids disagrees with option validity")
    if rec.get("gold"):
        if not rec["gold"]["expected"]:
            problems.append(f"{where}: gold without expected options")
        for expected in rec["gold"]["expected"]:
            if expected not in rec["valid_ids"]:
                problems.append(f"{where}: gold option {expected} is not world-valid")
    try:
        user = json.loads(rec["game_user"])
        offered = user[0]["offered_actions"]
        if offered != ids:
            problems.append(f"{where}: game_user offered_actions differ from options")
    except (json.JSONDecodeError, KeyError, IndexError, TypeError) as error:
        problems.append(f"{where}: game_user is not the expected JSON ({error})")


def dry_run(records: list[dict], backends: list[str], args) -> int:
    problems: list[str] = []
    for rec in records:
        check_record(rec, problems)
    system_path = Path(args.prompts).with_name("game_system.txt")
    system_text = system_path.read_text(encoding="utf-8") if system_path.exists() else ""
    if not system_text:
        problems.append(f"{system_path} missing (needed by qwen3_baseline)")
    sizes = [len(r["options"]) for r in records]
    valid_total = sum(len(r["valid_ids"]) for r in records)
    option_total = sum(sizes)
    print(f"Prompts: {len(records)}  kinds: {dict(Counter(r['kind'] for r in records))}  "
          f"gold: {sum(1 for r in records if r.get('gold'))}")
    print(f"Options per prompt: min {min(sizes)} median {statistics.median(sizes)} max {max(sizes)}; "
          f"world-valid share {valid_total / option_total:.2f}; prompts with no valid option "
          f"{sum(1 for r in records if not r['valid_ids'])}")
    print(f"Residents: {dict(Counter(r['resident'] for r in records))}")
    print(f"Hours covered: {len({int(r['hour']) for r in records})} distinct, weather: {dict(Counter(r['weather'] for r in records))}, "
          f"states: {dict(Counter(r['resident_state'] for r in records))}")
    for backend in backends:
        tokens, errors = [], 0
        for rec in records:
            try:
                if backend in TEMPERATURE:
                    payload, codes = logprob_payload(rec, args, backend)
                    json.dumps(payload)
                    assert len(codes) == len(rec["options"]) and len(set(codes)) == len(codes)
                    tokens.append(estimate_tokens(payload["prompt"]))
                elif backend == "llama_json_enum":
                    payload = json_enum_payload(rec, args)
                    json.dumps(payload)
                    assert payload["response_format"]["json_schema"]["schema"]["properties"]["action"]["enum"] == [o["id"] for o in rec["options"]]
                    tokens.append(estimate_tokens(json.dumps(payload["messages"])))
                elif backend == "llama_gbnf":
                    payload = gbnf_payload(rec, args)
                    assert payload["grammar"].count("::=") == 2 and all(o["id"] in payload["grammar"] for o in rec["options"])
                    tokens.append(estimate_tokens(payload["prompt"]))
                elif backend == "qwen3_baseline":
                    payload = baseline_payload(rec, args, system_text)
                    json.dumps(payload)
                    tokens.append(estimate_tokens(json.dumps(payload["messages"])))
                elif backend == "decide_gguf":
                    state, questions, labels = decide_args(rec)
                    assert len(labels) == len(set(labels)) and 2 <= len(labels) <= 255
                    tokens.append(estimate_tokens(state + json.dumps(questions)))
            except Exception as error:  # noqa: BLE001
                errors += 1
                problems.append(f"{backend}/{rec['id']}: request formatting failed: {type(error).__name__}: {error}")
        print(f"[{backend}] formatted {len(records) - errors}/{len(records)} requests; "
              f"est. prompt tokens p50 {percentile(tokens, .5):.0f} p95 {percentile(tokens, .95):.0f} max {max(tokens) if tokens else 0}")
    sample = records[0]
    if "llama_logprob_decider" in backends:
        payload, _ = logprob_payload(sample, args, "llama_logprob_decider")
        print("\n--- sample llama_logprob_decider prompt (%s) ---\n%s" % (sample["id"], payload["prompt"]))
    if "llama_gbnf" in backends:
        print("--- sample GBNF grammar ---\n" + gbnf_payload(sample, args)["grammar"])
    print("--- environment (nothing is loaded in --dry-run) ---")
    print("nvidia-smi:", nvidia_query("memory.used,utilization.gpu") or "not available", "(MiB used, % util)")
    for name in ("llama-server", "llama-quantize", "ollama"):
        print(f"{name}: {shutil.which(name) or 'NOT FOUND on PATH'}")
    for key, path in MODEL_FILES.items():
        print(f"model {key}: {'present' if path.exists() else 'MISSING'} {path}")
    for module in ("requests", "numpy", "llama_cpp", "transformers", "decider", "torch"):
        try:
            importlib.import_module(module)
            state = "importable"
        except Exception:  # noqa: BLE001
            state = "missing"
        print(f"python module {module}: {state}")
    print(f"decide_gguf.py: {'present' if (DECIDE_DIR / 'decide_gguf.py').exists() else 'MISSING'} {DECIDE_DIR}")
    if problems:
        print(f"\n{len(problems)} PROBLEM(S):")
        for line in problems[:40]:
            print("  " + line)
        return 1
    print("\nDry run OK: prompts and request formats validate; no model was loaded and no request was sent.")
    return 0


# --------------------------------------------------------------------------- main


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--prompts", default=str(BENCH_DIR / "prompts.jsonl"))
    parser.add_argument("--backend", choices=BACKENDS, help="backend to run (default with --dry-run: all)")
    parser.add_argument("--server", help="llama-server base URL (default http://127.0.0.1:11440); for qwen3_baseline the full "
                        "chat-completions URL (default http://127.0.0.1:11434/v1/chat/completions)")
    parser.add_argument("--model", help="model name sent to the server / label (Ollama needs the real tag)")
    parser.add_argument("--run-name", help="label for the result files (default: backend)")
    parser.add_argument("--decide-dir", default=str(DECIDE_DIR), help="folder with decide_gguf.py and decider_config.json")
    parser.add_argument("--gguf", help="GGUF file for decide_gguf (default: Decider Q8_0)")
    parser.add_argument("--decide-server", help="decide_gguf: use this llama-server (e.g. http://127.0.0.1:11440) for the logits "
                        "instead of llama-cpp-python (see decider_server.py)")
    parser.add_argument("--n-gpu-layers", type=int, default=-1, help="decide_gguf: -1 all on GPU, 0 CPU")
    parser.add_argument("--layout", choices=["state_first", "live_last"], help="override the plain prompt layout")
    parser.add_argument("--template", choices=["none", "chatml", "chatml_nothink", "lfm"], help="override the chat template")
    parser.add_argument("--temperature", type=float, help="override the readout temperature")
    parser.add_argument("--bias-codes", choices=["auto", "on", "off"], default="auto",
                        help="logit-bias the offered answer codes into the top-N (auto: Jeff only; see run_record)")
    parser.add_argument("--cache-prompt", action="store_true", help="let llama-server reuse the KV cache (off by default so latency is honest)")
    parser.add_argument("--limit", type=int, help="only the first N prompts (gold prompts come first)")
    parser.add_argument("--gold-only", action="store_true")
    parser.add_argument("--kind", choices=["action", "ledger"])
    parser.add_argument("--warmup", type=int, default=2, help="requests excluded from the metrics")
    parser.add_argument("--timeout", type=float, default=60.0)
    parser.add_argument("--control", help="results JSONL of the Qwen3 4B baseline, for agreement-with-control")
    parser.add_argument("--reorder-check", type=int, default=0, metavar="N",
                        help="lettered backends: rerun N prompts with the options reversed and count choice flips")
    parser.add_argument("--vram", action="store_true", help="sample nvidia-smi during the run (peak delta)")
    parser.add_argument("--out", default=str(BENCH_DIR / "results"))
    parser.add_argument("--self-test", action="store_true", help="check parsers and scoring on canned responses, then exit")
    parser.add_argument("--dry-run", action="store_true", help="validate prompts and request formatting; load nothing, send nothing")
    parser.add_argument("--force", action="store_true", help="run even if the GPU looks busy")
    parser.add_argument("--max-gpu-used-mib", type=int, default=1500, help="busy threshold before the run (a running llama-server counts!)")
    args = parser.parse_args()

    if args.self_test:
        return self_test()
    prompts_path = Path(args.prompts)
    if not prompts_path.exists():
        print(f"{prompts_path} not found. Capture first:\n  godot --headless --path . --script res://tools/decision_bench/capture_prompts.gd", file=sys.stderr)
        return 2
    records = load_prompts(prompts_path)
    if args.gold_only:
        records = [r for r in records if r.get("gold")]
    if args.kind:
        records = [r for r in records if r["kind"] == args.kind]
    if args.limit:
        records = records[: args.limit]
    if not records:
        print("no prompts selected", file=sys.stderr)
        return 2
    if args.dry_run:
        return dry_run(records, [args.backend] if args.backend else BACKENDS, args)

    if not args.backend:
        parser.error("--backend is required (or use --dry-run)")
    backend = args.backend
    args.server = args.server or ("http://127.0.0.1:11434/v1/chat/completions" if backend == "qwen3_baseline" else "http://127.0.0.1:11440")
    cpu_only = backend == "decide_gguf" and args.n_gpu_layers == 0
    busy = None if (args.force or cpu_only) else gpu_is_busy(args.max_gpu_used_mib, 20)
    if busy:
        print(f"Refusing to run: {busy}. Sprite generation owns the GPU. Use --force only when you know it is free "
              f"(a llama-server you started yourself also trips this; raise --max-gpu-used-mib).", file=sys.stderr)
        return 4
    context: dict = {}
    if backend == "qwen3_baseline":
        context["system"] = prompts_path.with_name("game_system.txt").read_text(encoding="utf-8")
    if backend == "decide_gguf":
        sys.path.insert(0, args.decide_dir)
        try:
            from decide_gguf import GGUFDecider  # type: ignore
        except ImportError as error:
            print(f"decide_gguf needs decider-ai, llama-cpp-python, transformers, numpy: {error}", file=sys.stderr)
            return 3
        if args.decide_server:
            sys.path.insert(0, str(Path(__file__).resolve().parent))
            from decider_server import make_server_decider  # type: ignore
            context["decider"] = make_server_decider(GGUFDecider, args.decide_dir, args.decide_server)
        else:
            context["decider"] = GGUFDecider(args.gguf or str(MODEL_FILES["decider_q8"]), n_gpu_layers=args.n_gpu_layers)

    control = load_control(args.control)
    run_name = args.run_name or backend
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    results: list[Result] = []
    with VramSampler() if args.vram else _NullContext() as sampler:
        for index, rec in enumerate(records):
            result = run_record(backend, rec, args, context)
            if index >= args.warmup:
                results.append(result)
            if (index + 1) % 25 == 0:
                print(f"  {index + 1}/{len(records)}", file=sys.stderr)
    extra = {"run_name": run_name, "server": args.server, "model": args.model, "template": args.template or (
        default_template(backend) if backend in TEMPERATURE else None), "layout": args.layout or (
        default_layout(backend) if backend in TEMPERATURE else None), "warmup_excluded": args.warmup,
        "cache_prompt": bool(args.cache_prompt)}
    if args.vram and sampler is not None:
        extra.update(sampler.report())
    if args.reorder_check and (backend in TEMPERATURE or backend == "decide_gguf"):
        extra["reorder_flip_rate"] = reorder_check(backend, records[: args.reorder_check], results, args, context)
    summary = summarize(results, backend, extra, control)
    summary["first_error"] = next((r.error for r in results if r.error), "")
    with (out_dir / f"{run_name}.jsonl").open("w", encoding="utf-8") as handle:
        for r in results:
            handle.write(json.dumps({"id": r.rec["id"], "choice": r.choice, "latency_ms": round(r.latency_ms, 2),
                                     "probs": r.probs, "error": r.error, "raw": r.raw[:200]}) + "\n")
    (out_dir / f"{run_name}.summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))
    if results and summary["errors"] == len(results):
        print(f"Every request failed (first error: {summary['first_error']}). Is the server up and the right model loaded?", file=sys.stderr)
        return 5
    return 0


def reorder_check(backend: str, records: list[dict], results: list[Result], args, context: dict) -> float | None:
    by_id = {r.rec["id"]: r for r in results}
    flips = total = 0
    for rec in records:
        if rec["id"] not in by_id or by_id[rec["id"]].choice is None:
            continue
        flipped = dict(rec, options=list(reversed(rec["options"])))
        again = run_record(backend, flipped, args, context)
        if again.choice is not None:
            total += 1
            flips += 1 if again.choice != by_id[rec["id"]].choice else 0
    return flips / total if total else None


class _NullContext:
    def __enter__(self):
        return None

    def __exit__(self, *exc) -> None:
        return None


if __name__ == "__main__":
    sys.exit(main())
