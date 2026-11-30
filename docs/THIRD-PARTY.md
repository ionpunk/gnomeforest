# Third-party downloads, licences and attributions

Kevin, 2026-11-28: downloads are fine and licences do not block work now, but record every downloaded model, asset, plugin or tool here. If GnomeForest ever ships commercially, anything with restrictive terms gets redrawn, replaced or paid for. Art made in this project is sourced in [art/SOURCES.md](../art/SOURCES.md).

| Item | Source | Licence / terms | Used for | Notes |
| --- | --- | --- | --- | --- |
| Decider 2B v12 GGUF (Q4_K_M, Q8_0) | https://huggingface.co/Mapika/decider-2b-GGUF | Apache-2.0 weights | #225 decision-model benchmark; Q4_K_M is the in-game System 1 chooser (`tools/start_chooser.ps1`) | Some training data is non-commercial or unlicensed; check before commercial use. |
| Jeff base v1.3 (safetensors) | https://huggingface.co/mstrasser/jeff-base | Apache-2.0 weights, MIT code | #225 benchmark | Training data not released; some sources CC BY-SA. |
| Jeff 0.8B BF16 GGUF (Zeph repack) | https://huggingface.co/ZephClick/jeff-qwen3.5-0.8b-gguf | Apache-2.0 (from base model) | #225 benchmark | Third-party conversion of jeff-legacy/Jeff-Qwen3.5-0.8B. |
| Qwen3.5-2B GGUF (Q4_K_M) | https://huggingface.co/unsloth/Qwen3.5-2B-GGUF | Apache-2.0 | #225 benchmark baseline | |
| LFM2.5-1.2B-Instruct GGUF (Q4_K_M) | https://huggingface.co/LiquidAI/LFM2.5-1.2B-Instruct-GGUF | LFM Open License v1.0 | #225 benchmark | Revenue thresholds apply to commercial use; licence copy on F:. |
| llama.cpp b12849 Windows CUDA 12.4 x64 build (and cudart DLLs) | https://github.com/ggml-org/llama.cpp/releases/tag/b12849 | MIT | #225 benchmark: `llama-server` for logprob and constrained-reply backends; serves the in-game chooser | Extracted to `F:\GnomeWorld\llama.cpp\bin`. |
| Python venv `F:\GnomeWorld\venv-decision`: decider-ai 1.5.0 (installed `--no-deps`), torch 2.15 (CPU), transformers 5.24, numpy 2.5, llama-cpp-python 0.3.30, sentencepiece, tiktoken, protobuf | PyPI (https://pypi.org/project/decider-ai/ and the others) | Check each package\'s own licence (decider-ai: see its PyPI page) | #225 benchmark: Decider\'s exact prompt builder and calibration | Outside the repo, never on C:. decider-ai pins numpy<2, which has no wheel for this Python; ignored. |
| Qwen3 4B Instruct 2507 Q4_K_M (Ollama `qwen3:4b-instruct-2507-q4_K_M`) | https://ollama.com/library/qwen3 | Apache-2.0 | The game's current local model; baseline in the benchmark | Already on `F:\ollama\models` before this session. |

Local model files live under `F:\GnomeWorld\models\`. Earlier tools and models (Godot, Ollama and Qwen3 4B, ComfyUI, SDXL, Pixel Art XL, FLUX.2 Klein and its LoRAs) predate this file; add them when next touched.

- `docs/concept/inspiration/deep_forest_pond.webp`: mood reference supplied by Kevin in chat 2026-11-28, source and licence unknown. Reference only; never ship it or trace it into game art.
