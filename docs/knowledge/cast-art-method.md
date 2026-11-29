# Cast art method (2026-11-28)

Ten proposed villagers ([docs/characters.md](../characters.md)) were made in two steps, both local on the GTX 1080.

1. **Concept art, the "source of truth".** `tools/biped_sheets/generate_concept.py`: SDXL Base + Pixel Art XL (LoRA 0.85, 20 steps, CFG 6.5), 768×1024, full body, front view, flat pale grey background, about 45 s per image. Three seeds per character. Reference only; never enlarged into sprites.
2. **Walk sheets.** `tools/biped_sheets/generate_biped_sheet.py` (the adopted Klein 4B + 4walk LoRA method), seeds 21 and 22, about 4.5 minutes each. Same one-line look as the concept art, from `tools/biped_sheets/cast.json`. Hand-held props go only in the concept prompt.

**What worked.** Seed 13 of the concept prompt gave the best gnome proportions and a clean background for nine of ten characters. The sheets held outfit, hat and colour for every character; hats and beards are the identity carriers at 32 px, so each look names a distinctive hat colour.
**Pitfalls.**
- "Character concept art" and "isolated" made SDXL draw item icons and a sprite-sheet layout around the figure. "A single character portrait illustration, one lone character only, nothing else in the image" plus negatives for icons and floating objects fixed it. Some seeds still add trees or a log.
- Describing an old woman beside "gnome" made two failures: a bearded wizard (the model reads "old gnome" as bearded), then a human grandmother. What worked for Hazel was "short stout", "big pointy ears", "round button nose", "no beard" and a tall pointed hat in the description, a negative prompt against beard and human proportions (per-character `neg_extra` in `cast.json`), and trying six seeds. Retry rule: if a female elder reads human, stress the hat and ears and the body proportion, not just her age.

Review page: `python tools/biped_sheets/build_cast_page.py` writes `.development/cast/report/cast.html`. Nothing is in `art/`; picking sheets and adopting them is Kevin's call.
