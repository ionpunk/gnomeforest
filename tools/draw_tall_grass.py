"""Draw a small, authored pixel-art tall-grass animation strip."""

from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
FRAME_SIZE = (16, 16)
PALETTE = {
    "shade": "#294331",
    "deep": "#405d3d",
    "leaf": "#628347",
    "sun": "#94a95a",
}
SWAY = (-1, 0, 0, 1)


def draw_frame(phase: int) -> Image.Image:
    image = Image.new("RGBA", FRAME_SIZE, (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    sway = SWAY[phase]
    brushed_bend = -2 if phase == 2 else 0

    # Rear blades form a sparse silhouette so the resident remains the focal subject.
    stems = [
        ((4, 14), (3 + sway + brushed_bend, 8), PALETTE["deep"]),
        ((6, 14), (5 + sway + brushed_bend, 5), PALETTE["leaf"]),
        ((8, 14), (8 + sway + brushed_bend, 3), PALETTE["deep"]),
        ((10, 14), (11 + sway + brushed_bend, 6), PALETTE["leaf"]),
        ((11, 14), (13 + sway + brushed_bend, 9), PALETTE["deep"]),
    ]
    for base, tip, color in stems:
        mid_x = round((base[0] + tip[0]) * 0.5)
        mid_y = round((base[1] + tip[1]) * 0.5)
        draw.line([base, (mid_x, mid_y), tip], fill=color)
        leaf_dir = -1 if tip[0] < base[0] else 1
        draw.point((tip[0] + leaf_dir, tip[1] + 1), fill=PALETTE["sun"])
        draw.point((tip[0] + leaf_dir * 2, tip[1] + 1), fill=color)

    # A grounded, low clump hides the roots and ties the blades together.
    draw.point((4, 14), fill=PALETTE["shade"])
    draw.line([(5, 14), (7, 13), (9, 14), (11, 14)], fill=PALETTE["shade"])
    draw.point((7, 14), fill=PALETTE["sun"])
    return image


def main() -> None:
    sheet = Image.new("RGBA", (FRAME_SIZE[0] * 4, FRAME_SIZE[1]), (0, 0, 0, 0))
    for phase in range(4):
        sheet.alpha_composite(draw_frame(phase), (phase * FRAME_SIZE[0], 0))
    sheet.save(ROOT / "art" / "tall_grass.png")


if __name__ == "__main__":
    main()
