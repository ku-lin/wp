"""Generate optimised background assets for the site hero/backdrop.

Source image is intentionally kept outside the repo; only derived, web-sized
copies are written into the site's static tree.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter

SOURCE = Path(r"C:\Users\zuziyi\Pictures\downloaded-image.png")
STATIC_IMG = Path(__file__).resolve().parents[1] / "static" / "images"

# (name, width, quality) - two sizes so phones do not download the wide one.
VARIANTS = (
    ("bg-wide", 2400, 82),
    ("bg-tall", 1200, 78),
)


def build_variant(image: Image.Image, width: int, quality: int, out_webp: Path, out_jpg: Path) -> None:
    ratio = width / image.width
    height = max(1, round(image.height * ratio))
    resized = image.resize((width, height), Image.LANCZOS)

    # The artwork is a touch flat behind text; a gentle contrast lift keeps the
    # snow highlights from turning into a grey wash.
    resized = ImageEnhance.Contrast(resized).enhance(1.06)
    resized = ImageEnhance.Color(resized).enhance(1.04)

    resized.save(out_webp, format="WEBP", quality=quality, method=6)
    resized.save(out_jpg, format="JPEG", quality=quality, optimize=True, progressive=True)

    print(f"{out_webp.name:22s} {resized.width}x{resized.height}  {out_webp.stat().st_size / 1024:8.1f} KB")
    print(f"{out_jpg.name:22s} {resized.width}x{resized.height}  {out_jpg.stat().st_size / 1024:8.1f} KB")


def build_tiny_blur(image: Image.Image, out: Path, width: int = 32) -> None:
    """A 32px blurred plate used as an instant backdrop before the real image lands."""
    ratio = width / image.width
    tiny = image.resize((width, max(1, round(image.height * ratio))), Image.LANCZOS)
    tiny = tiny.filter(ImageFilter.GaussianBlur(radius=1.2))
    tiny.save(out, format="WEBP", quality=52, method=6)
    print(f"{out.name:22s} {tiny.width}x{tiny.height}  {out.stat().st_size / 1024:8.1f} KB")


def main() -> None:
    if not SOURCE.exists():
        raise SystemExit(f"background source missing: {SOURCE}")

    STATIC_IMG.mkdir(parents=True, exist_ok=True)

    with Image.open(SOURCE) as raw:
        raw.load()
        image = raw.convert("RGB")

        for name, width, quality in VARIANTS:
            build_variant(
                image,
                width,
                quality,
                STATIC_IMG / f"{name}.webp",
                STATIC_IMG / f"{name}.jpg",
            )

        build_tiny_blur(image, STATIC_IMG / "bg-tiny.webp")


if __name__ == "__main__":
    main()
