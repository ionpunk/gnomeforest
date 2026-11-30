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

## Root-fall reference photos (2026-11-30)

Downloaded with Kevin's OK from Wikimedia Commons as references for generating the root-fall commons art (1600 px versions; kept in `.development/rootfall-refs/full/`, not shipped). Art derived from a CC BY-SA photo carries attribution and share-alike: name the photo below if such art is adopted.

| Ref | File (Commons) | Author | Licence |
|---|---|---|---|
| S0 | [2025-08-09 17 26 47 Roots of a fallen Coast Redwood in the Redwood Grove within Henry Cowell Redwoods State Park in Felton, Santa Cruz County, California.jpg](https://commons.wikimedia.org/wiki/File:2025-08-09_17_26_47_Roots_of_a_fallen_Coast_Redwood_in_the_Redwood_Grove_within_Henry_Cowell_Redwoods_State_Park_in_Felton,_Santa_Cruz_County,_California.jpg) | Famartin | CC BY-SA 4.0 |
| S1 | [Uprooted Redwood Tree.jpg](https://commons.wikimedia.org/wiki/File:Uprooted_Redwood_Tree.jpg) | Ramakrishna Gundra | CC BY-SA 4.0 |
| S2 | [Mossy root-soil plate below Little Haldon - geograph.org.uk - 1166708.jpg](https://commons.wikimedia.org/wiki/File:Mossy_root-soil_plate_below_Little_Haldon_-_geograph.org.uk_-_1166708.jpg) | Derek Harper | CC BY-SA 2.0 |
| S3 | [Root Plate - geograph.org.uk - 356082.jpg](https://commons.wikimedia.org/wiki/File:Root_Plate_-_geograph.org.uk_-_356082.jpg) | Ballogie | CC BY-SA 2.0 |
| P12 | [1959. Norman E. Johnson with old-growth Douglas-fir windfalls near Camp McDonald, Washington. (34325983645).jpg](https://commons.wikimedia.org/wiki/File:1959._Norman_E._Johnson_with_old-growth_Douglas-fir_windfalls_near_Camp_McDonald,_Washington._(34325983645).jpg) | R6, State &amp; Private Forestry, Forest Health Protection | Public domain |
| P13 | [Six men, one woman pose on large uprooted redwood.jpg](https://commons.wikimedia.org/wiki/File:Six_men,_one_woman_pose_on_large_uprooted_redwood.jpg) | Augustus William Ericson | Public domain |
| P1 | [Moss-covered tree roots.jpg](https://commons.wikimedia.org/wiki/File:Moss-covered_tree_roots.jpg) | Mar Mkrtchyan | CC0 |
| P7 | [Valley of the Giants (49838874061).jpg](https://commons.wikimedia.org/wiki/File:Valley_of_the_Giants_(49838874061).jpg) | BLM Oregon &amp; Washington | Public domain |

Adopted (Kevin 2026-11-30): `art/props/rootfall/ref-P1-s1.png` and `ref-P1-s2.png` (from P1, CC0) and `ref-P7-s1.png` (from P7, public domain), redrawn by Qwen Image Edit 2511 with `tools/biped_sheets/rootfall_from_refs.py` (seed 1 or 2), then colour-keyed and downsampled whole to 192×128. No attribution is required for these.
`art/props/logs/ref-P13-s1.png` (from P13, public domain) was redrawn the same way on a 1152×576 canvas and downsampled whole to 64×32 for the log pool.
