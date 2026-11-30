"""Animal walk sheets (C1): render with Godot (render_animals.gd), reduce to 96x128 game sheets.
Usage: python tools/animal_sheets/animal_sheets.py [name] [animal ...]   -> .development/animal-sheets/sheets/<name>_<animal>.png
The pond fish is rendered too but is not in the default set: `python tools/animal_sheets/animal_sheets.py k fish` -> k_fish.png.
Default preset is "k": renderer defaults plus saturation match and a maroon edge blend (see docs/knowledge/animal-sheet-research.md).
"""
import json, subprocess, sys
from pathlib import Path
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
OUT = REPO / ".development" / "animal-sheets"
import shutil
GODOT = shutil.which("godot") or "C:/Godot/godot.exe"
ANIMALS = ["fox", "cat", "wolf", "hedgehog", "rabbit", "frog", "owl"]
KEY = np.array([0, 255, 255])

# reduce levers: filter = nearest | box | mode ; cov = alpha coverage threshold (box/mode);
# colors = palette size (0 = none); sat = post saturation; contrast; outline_post = add dark 1px edge inside silhouette
RDEF = {"filter": "nearest", "cov": 0.5, "colors": 0, "sat": 1.0, "contrast": 1.0, "speck": True,
        "match": {"S": 0.5},      # dict(S=mean saturation, V10=, V90=) : per-sheet affine match of interior S and V to the humanoids
        "edge_col": [46, 25, 38], "edge_mix": 0.55}   # recolour silhouette edge pixels towards the humanoid outline colour


def render(name, levers, only=""):
    OUT.mkdir(exist_ok=True)
    cfg = OUT / f"{name}.json"
    cfg.write_text(json.dumps({"name": name, "levers": levers}))
    cmd = [GODOT, "--path", str(REPO), "-s", "res://tools/animal_sheets/render_animals.gd", "--",
           f"cfg={cfg}", f"out={OUT / 'grids'}"] + ([f"only={only}"] if only else [])
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
    err = [l for l in (r.stdout + r.stderr).splitlines() if "ERROR" in l or "SCRIPT" in l or "Parse" in l]
    if err:
        print("\n".join(err[:20]))
    return r


def reduce_cell(cell_img, f, rl):
    a = np.asarray(cell_img.convert("RGB")).astype(np.int32)
    size = a.shape[0] // f
    bg = (np.abs(a - KEY).max(axis=2) <= 24)
    out = np.zeros((size, size, 4), np.uint8)
    flt = rl["filter"]
    for y in range(size):
        for x in range(size):
            blk = a[y * f:(y + 1) * f, x * f:(x + 1) * f].reshape(-1, 3)
            bb = bg[y * f:(y + 1) * f, x * f:(x + 1) * f].reshape(-1)
            if flt == "nearest":
                c = a[y * f + f // 2, x * f + f // 2]
                if not bg[y * f + f // 2, x * f + f // 2]:
                    out[y, x] = [*c, 255]
                continue
            fg = blk[~bb]
            if len(fg) / len(blk) < rl["cov"]:
                continue
            if flt == "box":
                c = fg.mean(axis=0)
            else:  # mode over coarse-quantised colours, average inside the winning bucket
                q = (fg // 12)
                keys = q[:, 0] * 10000 + q[:, 1] * 100 + q[:, 2]
                u, inv, cnt = np.unique(keys, return_inverse=True, return_counts=True)
                c = fg[inv == cnt.argmax()].mean(axis=0)
            out[y, x] = [*np.clip(c, 0, 255).astype(np.uint8), 255]
    return Image.fromarray(out, "RGBA")


def speck_clear(img):
    a = np.array(img)
    al = a[:, :, 3] > 0
    p = np.pad(al, 1)
    nb = sum(p[1 + dy:1 + dy + al.shape[0], 1 + dx:1 + dx + al.shape[1]] for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dx or dy)
    a[al & (nb == 0)] = 0
    return Image.fromarray(a, "RGBA")


def _rgb2hsv(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx, mn = rgb.max(-1), rgb.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rc = m & (mx == r); gc = m & (mx == g) & ~rc; bc = m & ~rc & ~gc
    h[rc] = ((g - b)[rc] / d[rc]) % 6
    h[gc] = (b - r)[gc] / d[gc] + 2
    h[bc] = (r - g)[bc] / d[bc] + 4
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0)
    return np.stack([h / 6.0, s, mx], -1)


def _hsv2rgb(hsv):
    h, s, v = hsv[..., 0] * 6.0, hsv[..., 1], hsv[..., 2]
    i = np.floor(h).astype(int) % 6
    f = h - np.floor(h)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    out = np.zeros(hsv.shape)
    for k, (a, b, c) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[m] = np.stack([a, b, c], -1)[m]
    return out


def style_match(sheet, rl):
    a = np.array(sheet).astype(np.float64)
    al = a[:, :, 3] > 0
    p = np.pad(al, 1)
    edge = al & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
    inner = al & ~edge
    hsv = _rgb2hsv(a[:, :, :3] / 255.0)
    m = rl["match"]
    if m and inner.sum() > 20:
        S, V = hsv[:, :, 1][inner], hsv[:, :, 2][inner]
        ks = np.clip(m["S"] / max(S.mean(), 1e-3), 0.7, 1.6)
        lo, hi = np.percentile(V, 10), np.percentile(V, 90)
        hsv[:, :, 1] = np.clip(hsv[:, :, 1] * ks, 0, 1)
        if "V90" in m:
            k = np.clip((m["V90"] - m["V10"]) / max(hi - lo, 1e-3), 0.8, 1.8)
            hsv[:, :, 2] = np.clip(m["V10"] + (hsv[:, :, 2] - lo) * k, 0, 1)
        rgb = _hsv2rgb(hsv)
        a[:, :, :3][inner] = (rgb * 255)[inner]
    if rl["edge_col"] is not None:
        ec = np.array(rl["edge_col"], np.float64)
        a[:, :, :3][edge] = a[:, :, :3][edge] * (1 - rl["edge_mix"]) + ec * rl["edge_mix"]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def post(sheet, rl):
    if rl["match"] or rl["edge_col"] is not None:
        sheet = style_match(sheet, rl)
    if rl["colors"]:
        a = np.array(sheet)
        m = a[:, :, 3] > 0
        px = Image.fromarray(a[:, :, :3][m].reshape(1, -1, 3), "RGB")
        q = px.quantize(rl["colors"], method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
        a[:, :, :3][m] = np.asarray(q).reshape(-1, 3)
        sheet = Image.fromarray(a, "RGBA")
    if rl["sat"] != 1.0 or rl["contrast"] != 1.0:
        a = np.array(sheet).astype(np.float32)
        rgb = a[:, :, :3]
        g = (rgb * [0.3, 0.59, 0.11]).sum(axis=2, keepdims=True)
        rgb = g + (rgb - g) * rl["sat"]
        rgb = (rgb - 110) * rl["contrast"] + 110
        a[:, :, :3] = np.clip(rgb, 0, 255)
        sheet = Image.fromarray(a.astype(np.uint8), "RGBA")
    return sheet


def reduce_grid(path, cell, rl):
    rl = {**RDEF, **rl}
    g = Image.open(path).convert("RGB")
    f = cell // 32
    sheet = Image.new("RGBA", (96, 128), (0, 0, 0, 0))
    for r in range(4):
        for c in range(3):
            s = reduce_cell(g.crop((c * cell, r * cell, (c + 1) * cell, (r + 1) * cell)), f, rl)
            if rl["speck"]:
                s = speck_clear(s)
            sheet.paste(s, (c * 32, r * 32))
    return post(sheet, rl)


def run(name, lev, rl, animals=ANIMALS):
    (OUT / "sheets").mkdir(parents=True, exist_ok=True)
    cell = int(lev.get("cell", 128))
    if len(animals) == 1:
        render(name, lev, animals[0])
    else:
        render(name, lev)
    for an in animals:
        p = OUT / "grids" / f"{name}_{an}.png"
        if p.exists():
            reduce_grid(p, cell, rl).save(OUT / "sheets" / f"{name}_{an}.png")


def contact(name, animals=ANIMALS, scale=4, path=None):
    """One preview image: per animal the 3x4 sheet (4x) laid out in a row."""
    tiles = [Image.open(OUT / "sheets" / f"{name}_{a}.png") for a in animals if (OUT / "sheets" / f"{name}_{a}.png").exists()]
    W = sum(t.width for t in tiles) * scale + 8 * len(tiles)
    img = Image.new("RGBA", (W, 128 * scale), (74, 90, 74, 255))
    x = 0
    for t in tiles:
        img.alpha_composite(t.resize((t.width * scale, t.height * scale), Image.NEAREST), (x, 0))
        x += t.width * scale + 8
    p = path or (OUT / f"contact_{name}.png")
    img.convert("RGB").save(p)
    return p


if __name__ == "__main__":
    args = sys.argv[1:]
    name = args[0] if args else "k"
    animals = args[1:] or ANIMALS
    run(name, {}, {}, animals)
    print(contact(name, animals))
