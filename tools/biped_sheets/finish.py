"""Shared finishing: key the flat background, downsample the whole cell with nearest, edge-matte, clear specks.
Mirrors SpriteGenerator/spritegen.py finish() so experiment output follows the project's allowed preparation."""
import sys
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(REPO / "SpriteGenerator"), str(REPO / "tools")]
import prepare_comfyui_sprite  # noqa: E402
from edge_matting import refine_edges  # noqa: E402
from spritegen import corner_key  # noqa: E402


def to_sprite(cell, size=32, key=None):
    cell = cell.convert("RGB")
    if key is None:
        key, _ = corner_key(cell)
    sprite, removed = prepare_comfyui_sprite.prepare(cell, (size, size), key)
    sprite = refine_edges(cell, sprite, key)
    prepare_comfyui_sprite.remove_isolated_specks(sprite)
    return sprite


def sheet_from_grid(grid_img, cols, rows, keep_cols=3, size=32, key=None):
    """Cut a cols x rows grid into cells, finish each, return a (keep_cols*size) x (rows*size) RGBA sheet."""
    cw, ch = grid_img.width // cols, grid_img.height // rows
    if key is None:
        key, _ = corner_key(grid_img)
    out = Image.new("RGBA", (keep_cols * size, rows * size), (0, 0, 0, 0))
    for r in range(rows):
        for c in range(keep_cols):
            cell = grid_img.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            out.paste(to_sprite(cell, size, key), (c * size, r * size))
    return out


def preview(sheet, path, scale=4, bg=(74, 90, 74)):
    big = Image.new("RGBA", (sheet.width * scale, sheet.height * scale), bg + (255,))
    big.alpha_composite(sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST))
    big.convert("RGB").save(path)
