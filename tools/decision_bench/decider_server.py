"""Decider's exact prompt and calibration, with the model run by a llama-server instead of llama-cpp-python.

The llama-cpp-python CPU wheels crash (illegal instruction) on the i7-8700K for this model, and a CUDA wheel
needs a compiler, so this reuses `decide_gguf.GGUFDecider` for everything except the logits: the prompt ids
come from decider.prompt.build, the server returns the top log-probabilities at the last position, and the
letter probabilities are renormalised with Decider's own temperature. Softmax over the option letters is
unchanged by using log-probabilities instead of raw logits. Single-question prompts only (one slot, last token).
"""
import json
import os
import urllib.request

import numpy as np


def make_server_decider(base_class, folder: str, server: str):
    from decider import temperature as TT
    from decider.prompt import letter_ids
    from transformers import AutoTokenizer

    class ServerDecider(base_class):
        def __init__(self):
            cfg = json.load(open(os.path.join(folder, "decider_config.json")))
            (self.T, self.T_by_type), _ = TT.from_config(cfg)
            self.name = "decider-" + str(cfg.get("version", "dev")) + "-server"
            self.tok = AutoTokenizer.from_pretrained(folder)
            self.letters = np.asarray(letter_ids(self.tok))
            self.server = server.rstrip("/")

        def _slot_logits(self, ids, slots):
            assert list(slots) == [len(ids) - 1], "server readout supports one question per prompt"
            body = {"prompt": [int(i) for i in ids], "n_predict": 1, "n_probs": 512, "temperature": 0.0,
                    "cache_prompt": False, "stream": False}
            request = urllib.request.Request(self.server + "/completion", json.dumps(body).encode("utf-8"),
                                             {"Content-Type": "application/json"})
            with urllib.request.urlopen(request, timeout=300) as response:
                payload = json.load(response)
            top = payload["completion_probabilities"][0]
            entries = top.get("top_logprobs") or top.get("top_probs") or []
            by_id = {}
            for entry in entries:
                value = entry.get("logprob")
                if value is None:
                    value = float(np.log(max(entry.get("prob", 1e-12), 1e-12)))
                by_id[int(entry["id"])] = value
            floor = min(by_id.values()) - 5.0 if by_id else -30.0
            return [np.asarray([by_id.get(int(letter), floor) for letter in self.letters], dtype=np.float64)]

    return ServerDecider()
