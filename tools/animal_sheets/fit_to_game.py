"""Fits rendered animal sheets (k_<animal>.png) to the game's resident sprite conventions.

Usage: python tools/animal_sheets/fit_to_game.py [--sheets DIR] [--out art] [--animal NAME ...]
Default is the seven land animals. The pond fish (k_fish.png -> fish.png) is opt-in: it only runs with
`--animal fish`, so a plain run never overwrites art/fish.png. Preview first with `--animal fish --out DIR`.

The renderer puts feet on the frame's last pixel row; the game's residents stand on a fixed
ground row with a clear bottom margin. This step only moves pixels inside each 32 x 32 frame
(no scaling, no repainting):
- every grounded frame is shifted vertically so its lowest pixel sits on the species' ground row;
- hopping animals (frog, rabbit) keep the hop's lift relative to their grounded frames, and the
  airborne pose moves out of column 1, because the game uses column 1 as the idle pose.
- swimmers (fish) float on the pivot instead of standing: the three frames of a row share one shift so the
  deepest pixel of the row sits on the fish's baseline, and the tail sweep does not bob the body.
"""
import argparse
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
# animal -> (game file, ground row = alpha bbox bottom, exclusive; matches the art it replaces)
TARGETS = {
    "frog": ("frog.png", 29), "rabbit": ("rabbit.png", 30), "hedgehog": ("hedgehog.png", 31),
    "owl": ("owl.png", 30), "cat": ("scratchy.png", 30), "wolf": ("wolfy.png", 31),
    "fox": ("rowan.png", 30),
}
EXTRA = {"fish": ("fish.png", 23), "sheep": ("sheep.png", 31), "cow": ("cow.png", 31)}  # sheep and cow: pasture residents (2026-11-30)  # opt-in targets; side views end at row 22, matching the old sheet's pivot
SWIMMERS = {"fish"}
HOPPERS = {"frog", "rabbit"}
CELL = 32


def bbox(frame):
    return frame.getchannel("A").getbbox()


def shifted(frame, dy):
    out = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    out.alpha_composite(frame, (0, dy))
    return out


def fit(sheet, animal, ground):
    rows, cols = sheet.height // CELL, sheet.width // CELL
    out = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
    for row in range(rows):
        frames = [sheet.crop((c * CELL, row * CELL, (c + 1) * CELL, (row + 1) * CELL)) for c in range(cols)]
        if animal in HOPPERS:
            # Columns from the renderer: crouch, airborne, land. Use airborne, crouch, land so idle
            # (column 1) is grounded and the walk (0, 1, 2, 1) still reads as a hop.
            frames = [frames[1], frames[0], frames[2]]
            dy = ground - bbox(frames[1])[3]
            placed = []
            for frame in frames:
                top = bbox(frame)[1]
                placed.append(shifted(frame, max(dy, -top)))  # never clip the top of a high hop
        elif animal in SWIMMERS:
            dy = ground - max(bbox(f)[3] for f in frames if bbox(f))
            placed = [shifted(f, dy) for f in frames]
        else:
            placed = [shifted(f, ground - bbox(f)[3]) if bbox(f) else f for f in frames]
        for col, frame in enumerate(placed):
            out.alpha_composite(frame, (col * CELL, row * CELL))
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sheets", default=str(ROOT / ".development" / "animal-sheets" / "sheets"))
    parser.add_argument("--out", default=str(ROOT / "art"))
    parser.add_argument("--animal", nargs="+", default=list(TARGETS), choices=list(TARGETS) + list(EXTRA))
    args = parser.parse_args()
    targets = {**TARGETS, **EXTRA}
    for animal in args.animal:
        name, ground = targets[animal]
        src = pathlib.Path(args.sheets) / ("k_%s.png" % animal)
        fitted = fit(Image.open(src).convert("RGBA"), animal, ground)
        fitted.save(pathlib.Path(args.out) / name)
        print("wrote", name, "from", src.name, "ground", ground)


if __name__ == "__main__":
    main()
