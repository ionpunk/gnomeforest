"""Compare the structured and prose prompt forms on a real local model through an OpenAI-style endpoint.

Needs a dump from a scratch Godot script (see docs/knowledge/prompt-forms-local.md): a JSON list of records
{resident, hour, offered, goals, form0:{system,user}, form1:{system,user}}, one resident per request, built
with GladeBrain._prompt_context. Mirrors the game's own request (no sampling overrides, 160 tokens).

usage: python compare_forms.py dump.json [--model qwen3:4b-instruct-2507-q4_K_M] [--limit 36]
         [--url http://127.0.0.1:11434/v1/chat/completions] [--out results.json]
"""
import argparse
import json
import statistics
import time
import urllib.request


def ask(url: str, model: str, system: str, user: str) -> dict:
    body = {"model": model, "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
            "max_completion_tokens": 160, "stream": False}
    request = urllib.request.Request(url, json.dumps(body).encode("utf-8"), {"Content-Type": "application/json"})
    started = time.time()
    with urllib.request.urlopen(request, timeout=300) as response:
        payload = json.load(response)
    elapsed = time.time() - started
    usage = payload.get("usage", {})
    return {"seconds": elapsed, "text": payload["choices"][0]["message"].get("content", ""),
            "prompt_tokens": usage.get("prompt_tokens", 0), "completion_tokens": usage.get("completion_tokens", 0)}


def score(record: dict, text: str) -> dict:
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = cleaned.strip("`").removeprefix("json").strip()
    try:
        reply = json.loads(cleaned)
    except json.JSONDecodeError:
        return {"json": False, "action": False, "thought": False}
    entry = reply.get(record["resident"]) if isinstance(reply, dict) else None
    if not isinstance(entry, dict):
        return {"json": True, "action": False, "thought": False}
    action = entry.get("action")
    allowed = set(record["offered"]) | set(record["goals"])
    return {"json": True, "action": action is None or action in allowed,
            "thought": bool(str(entry.get("thought", "")).strip())}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("dump")
    parser.add_argument("--model", default="qwen3:4b-instruct-2507-q4_K_M")
    parser.add_argument("--url", default="http://127.0.0.1:11434/v1/chat/completions")
    parser.add_argument("--limit", type=int, default=36)
    parser.add_argument("--out", default="")
    args = parser.parse_args()
    records = json.load(open(args.dump, encoding="utf-8"))
    step = max(1, len(records) // args.limit)
    records = records[::step][: args.limit]
    ask(args.url, args.model, "Reply with {}.", "{}")  # warm-up: load the model
    results = {"form0": [], "form1": []}
    for index, record in enumerate(records):
        order = ["form0", "form1"] if index % 2 == 0 else ["form1", "form0"]
        for form in order:
            got = ask(args.url, args.model, record[form]["system"], record[form]["user"])
            got.update(score(record, got["text"]))
            got["resident"] = record["resident"]
            results[form].append(got)
    for form, rows in results.items():
        seconds = [row["seconds"] for row in rows]
        print(f"{form}: n={len(rows)} median {statistics.median(seconds):.2f}s mean {statistics.mean(seconds):.2f}s "
              f"prompt {statistics.mean(r['prompt_tokens'] for r in rows):.0f} tok "
              f"completion {statistics.mean(r['completion_tokens'] for r in rows):.0f} tok "
              f"json {sum(r['json'] for r in rows)}/{len(rows)} action {sum(r['action'] for r in rows)}/{len(rows)} "
              f"thought {sum(r['thought'] for r in rows)}/{len(rows)}")
    if args.out:
        json.dump(results, open(args.out, "w", encoding="utf-8"), indent=1)


if __name__ == "__main__":
    main()
