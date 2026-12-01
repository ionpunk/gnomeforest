"""Unattended 16 x 16 inventory item art (overnight run 2026-12-01).

For each item id below with no art/items/<id>/*.png yet: run SpriteGenerator/spritegen.cmd for 8
candidates at 16 x 16, score them with the village run's checks (whole object, sane coverage, no
leftover cream, one main shape) and copy the best three into art/items/<id>/ as
batch-<batch>-<NN>.png. UniqueArt uses the first name in sort order as the default look; the
others are spares to switch to by right-click. Existing art is never touched.

Usage: python tools/item_art/run_item_art.py [ids comma-separated]
"""
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "village_art"))
from run_village_art import score  # noqa: E402

ITEMS = ROOT / "art" / "items"
SPRITEGEN = ROOT / "SpriteGenerator" / "spritegen.cmd"
LOG = ROOT / ".development" / "item-art" / "run.log"
STYLE = ("muted woodland colors, top-down three-quarter view, one complete isolated object centered with "
         "margin on a plain flat background, no ground plane, no cast shadow")
NEGATIVE = ("people, characters, gnome, animal, text, sign letters, landscape, forest scene, multiple objects, "
            "cropped subject, ground tile, basket, plate, table")
PROMPTS = {
    "packed_berry": "one small plump red forest berry wrapped in a green leaf bundle tied with grass, tiny inventory item",
    "clover_sprig": "one small sprig of green three-leaf clover with a pink clover flower, tiny inventory item",
    "ridge_stone": "one small smooth pale grey ridge stone, flat and rounded, tiny inventory item",
    "loaf": "one small round golden brown loaf of bread with a scored top, tiny inventory item",
}


def log(line):
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"{datetime.now():%H:%M:%S} {line}\n")
    print(line, flush=True)


def run_one(item_id):
    out = ITEMS / item_id
    if out.exists() and any(out.glob("*.png")):
        log(f"{item_id}: has art, skipped")
        return
    prompt = f"{PROMPTS[item_id]}, {STYLE}"
    result = subprocess.run(["cmd", "/c", str(SPRITEGEN), "16", "16", prompt, "8", "--negative", NEGATIVE],
                            cwd=SPRITEGEN.parent, capture_output=True, text=True, encoding="utf-8", errors="replace")
    match = re.search(r"Batch: (\S+)", result.stdout)
    if not match:
        log(f"{item_id}: spritegen failed: {result.stdout[-400:]} {result.stderr[-400:]}")
        return
    batch = Path(match.group(1))
    scored = []
    for path in sorted((batch / "final").glob("*.png")):
        s = score(path)
        if s is not None:
            scored.append((s, path))
    if not scored:
        log(f"{item_id}: no usable candidate in {batch.name}")
        return
    scored.sort(reverse=True)
    out.mkdir(parents=True, exist_ok=True)
    kept = []
    for rank, (_, path) in enumerate(scored[:3]):
        number = path.stem.rsplit("-", 1)[-1]
        # The best gets the first name in sort order so it is the default look.
        name = f"{batch.name}-{rank}{number}.png"
        shutil.copyfile(path, out / name)
        kept.append(name)
    log(f"{item_id}: {batch.name} kept {', '.join(kept)} (usable {len(scored)})")


def main():
    ids = sys.argv[1].split(",") if len(sys.argv) > 1 else list(PROMPTS)
    log(f"=== run: {', '.join(ids)}")
    for item_id in ids:
        run_one(item_id)
    log("ALL DONE")


if __name__ == "__main__":
    main()
