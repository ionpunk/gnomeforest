"""Unattended Lanternfold art run (Kevin 2026-11-30: generate every placed placeholder prop, auto-pick
the cleanest candidate, review later by right-clicking in game).

For each sprite id in prompts.json that is placed in art/village/manifest.json and has no
art/village/<id>.png yet: run SpriteGenerator/spritegen.cmd (8 candidates at the manifest size),
score each prepared candidate, copy every usable one to art/village/candidates/<id>/NN.png, copy the
best to art/village/<id>.png, and record it in candidates/index.json and the run log. Existing art is
never touched. Re-running skips finished ids, so the run can resume.

Usable means: whole object (no opaque pixel on the canvas edge), 6-88% coverage, at most 3% pale
unsaturated pixels (leftover cream background), and one main shape
(the largest connected blob holds at least 95% of the opaque pixels). The best has the most solid
single shape. If no candidate is usable the id is left as a placeholder and logged.

Usage: python tools/village_art/run_village_art.py [ids comma-separated]
"""
import json
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
VILLAGE = ROOT / "art" / "village"
CANDIDATES = VILLAGE / "candidates"
LOG = ROOT / ".development" / "village-art" / "run.log"
PROMPTS = json.loads((Path(__file__).parent / "prompts.json").read_text(encoding="utf-8"))
SPRITEGEN = ROOT / "SpriteGenerator" / "spritegen.cmd"


def log(line):
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"{datetime.now():%H:%M:%S} {line}\n")
    print(line, flush=True)


def score(path):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    a = im.getchannel("A").load()
    opaque = [(x, y) for y in range(h) for x in range(w) if a[x, y] > 127]
    if not opaque:
        return None
    if any(x in (0, w - 1) or y in (0, h - 1) for x, y in opaque):
        return None
    coverage = len(opaque) / (w * h)
    if not 0.06 <= coverage <= 0.88:
        return None
    # Leftover background: pale, unsaturated pixels (the default key is light cream).
    px = im.load()
    pale = sum(1 for x, y in opaque if min(px[x, y][:3]) > 190 and max(px[x, y][:3]) - min(px[x, y][:3]) < 30)
    if pale / len(opaque) > 0.03:
        return None
    seen, best = set(), 0
    solid = set(opaque)
    for start in opaque:
        if start in seen:
            continue
        stack, size = [start], 0
        seen.add(start)
        while stack:
            x, y = stack.pop()
            size += 1
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n in solid and n not in seen:
                    seen.add(n)
                    stack.append(n)
        best = max(best, size)
    main = best / len(opaque)
    if main < 0.95:
        return None
    return main + 0.2 * min(coverage, 0.5)


def run_one(sprite_id, size):
    prompt = f"{PROMPTS[sprite_id]}, {PROMPTS['_style']}"
    result = subprocess.run(["cmd", "/c", str(SPRITEGEN), str(size[0]), str(size[1]), prompt, "8",
                             "--negative", PROMPTS["_negative"]],
                            cwd=SPRITEGEN.parent, capture_output=True, text=True, encoding="utf-8", errors="replace")
    match = re.search(r"Batch: (\S+)", result.stdout)
    if not match:
        log(f"{sprite_id}: spritegen failed: {result.stdout[-400:]} {result.stderr[-400:]}")
        return
    batch = Path(match.group(1))
    finals = sorted((batch / "final").glob("*.png"))
    scored = []
    for path in finals:
        s = score(path)
        if s is not None:
            scored.append((s, path))
    if not scored:
        log(f"{sprite_id}: no usable candidate in {batch.name} (left as placeholder)")
        return
    out = CANDIDATES / sprite_id
    out.mkdir(parents=True, exist_ok=True)
    kept = []
    for _, path in scored:
        number = path.stem.rsplit("-", 1)[-1]
        shutil.copyfile(path, out / f"{number}.png")
        kept.append(number)
    best = max(scored)[1]
    pick = best.stem.rsplit("-", 1)[-1]
    shutil.copyfile(best, VILLAGE / f"{sprite_id}.png")
    index_path = CANDIDATES / "index.json"
    index = json.loads(index_path.read_text(encoding="utf-8")) if index_path.exists() else {}
    index[sprite_id] = {"pick": pick, "candidates": sorted(kept)}
    index_path.write_text(json.dumps(index, indent=1) + "\n", encoding="utf-8")
    log(f"{sprite_id}: {batch.name} pick {pick}, usable {','.join(sorted(kept))}")


def main():
    manifest = json.loads((VILLAGE / "manifest.json").read_text(encoding="utf-8"))
    placed = {p["sprite"] for p in manifest["placements"]}
    wanted = sys.argv[1].split(",") if len(sys.argv) > 1 else [k for k in PROMPTS if not k.startswith("_")]
    todo = [i for i in wanted if i in placed and not (VILLAGE / f"{i}.png").exists()]
    log(f"=== run: {len(todo)} sprites")
    for n, sprite_id in enumerate(todo, 1):
        log(f"[{n}/{len(todo)}] {sprite_id} {manifest['sprites'][sprite_id]['size']}")
        run_one(sprite_id, manifest["sprites"][sprite_id]["size"])
    log("ALL DONE")


if __name__ == "__main__":
    main()
