"""Generate every Policy Pal logo/icon asset from the two masters in tool/brand/source/.

    logo_square.svg   vector source; rendered to a sharp 2048px master with headless Chrome/Edge
    logo_square.png   full-bleed square, no transparency -> used only if there is no SVG
    logo_rounded.png  rounded tile, transparent corners  -> supplies the corner shape for the rounded master

    rounded master -> in-app logo, legacy Android icon, pre-12 splash
    square master  -> iOS app icon, Play Store icon, Android adaptive icon

Run from mobile-app/ (needs Pillow, e.g. the backend venv):
    ../backend-python/venv/Scripts/python.exe tool/brand/generate_icons.py

When final artwork arrives, replace the two masters (ideally 1024px or larger) and run it again.
The Android adaptive foreground is derived: the artwork is shrunk into the 66dp safe zone so round
masks never cut the wordmark, and the page is extended down to the bottom edge so it still bleeds off.
"""

import json
import math
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]  # mobile-app/
SRC = ROOT / "tool" / "brand" / "source"
OUT = ROOT / "tool" / "brand" / "out"
RES = ROOT / "android" / "app" / "src" / "main" / "res"
IOS = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"

BRAND_BLUE = (0x2F, 0x5B, 0xF5)
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
ADAPTIVE_PX = 432  # 108dp @ xxxhdpi
SAFE_RADIUS = 132  # 66dp safe-zone circle @ xxxhdpi
MARGIN = 6  # keep artwork a little inside the safe zone


def resize(im, size):
    return im.resize((size, size), Image.LANCZOS)


def is_artwork(p, threshold=60):
    return sum(abs(a - b) for a, b in zip(p[:3], BRAND_BLUE)) > threshold


def adaptive_foreground(square, px=ADAPTIVE_PX):
    """The adaptive foreground (artwork in the safe zone on brand blue) at px square."""
    return adaptive_layers(square, px, with_monochrome=False)[0]


def adaptive_layers(square, px=ADAPTIVE_PX, with_monochrome=True):
    """Return (foreground RGBA, monochrome RGBA or None) at px square (default 432 = 108dp @ xxxhdpi)."""
    ADAPTIVE = px
    k = px / ADAPTIVE_PX
    SAFE = SAFE_RADIUS * k
    GAP = MARGIN * k
    sq = square.convert("RGB")
    w, h = sq.size
    px = sq.load()
    # The "important" artwork: wordmark + page top, i.e. everything above the page's lower part.
    pts = [(x, y) for y in range(0, int(h * 0.82), 2) for x in range(0, w, 2) if is_artwork(px[x, y])]
    min_y = min(y for _, y in pts)
    max_y = max(y for _, y in pts)
    cx = w / 2
    cy = (min_y + max_y) / 2
    far = max(math.hypot(x - cx, y - cy) for x, y in pts)
    scale = (SAFE - GAP) / far

    size = round(w * scale)
    art = sq.resize((size, size), Image.LANCZOS)
    left = round(ADAPTIVE / 2 - cx * scale)
    top = round(ADAPTIVE / 2 - cy * scale)

    fg = Image.new("RGB", (ADAPTIVE, ADAPTIVE), BRAND_BLUE)
    fg.paste(art, (left, top))
    # Extend the page (bottom row of the artwork) down to the canvas edge so it still bleeds off.
    bottom = top + size
    if bottom < ADAPTIVE:
        strip = fg.crop((0, bottom - 1, ADAPTIVE, bottom)).resize((ADAPTIVE, ADAPTIVE - bottom + 1))
        fg.paste(strip, (0, bottom - 1))

    if not with_monochrome:
        return fg.convert("RGBA"), None

    # Monochrome (Android 13 themed icons): alpha = how far a pixel is from the brand blue,
    # so the white wordmark and the page show, and the blue "Pal" is cut out of the page.
    full = math.dist((255, 255, 255), BRAND_BLUE)
    mono = Image.new("RGBA", fg.size, (255, 255, 255, 0))
    fpx, mpx = fg.load(), mono.load()
    for y in range(ADAPTIVE):
        for x in range(ADAPTIVE):
            a = min(255, round(255 * math.dist(fpx[x, y], BRAND_BLUE) / full * 1.15))
            mpx[x, y] = (255, 255, 255, a)
    return fg.convert("RGBA"), mono


MASTER_PX = 2048
BROWSERS = [
    pathlib.Path(r"C:\Program Files\Google\Chrome\Application\chrome.exe"),
    pathlib.Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"),
]


def render_svg(svg_path):
    """Render the vector logo to a MASTER_PX square PNG with headless Chrome/Edge."""
    import shutil
    import subprocess
    import tempfile

    browser = next((b for b in BROWSERS if b.exists()), None)
    if browser is None:
        raise SystemExit("No Chrome/Edge found to render the SVG; export logo_square.png at 2048px instead.")
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        shutil.copy(svg_path, tmp / "logo.svg")
        (tmp / "render.html").write_text(
            '<!doctype html><body style="margin:0"><img src="logo.svg" '
            f'style="display:block;width:{MASTER_PX}px;height:{MASTER_PX}px"></body>'
        )
        out = tmp / "out.png"
        subprocess.run(
            [str(browser), "--headless=new", "--disable-gpu", "--hide-scrollbars",
             "--force-device-scale-factor=1", f"--window-size={MASTER_PX},{MASTER_PX}",
             f"--user-data-dir={tmp / 'profile'}", f"--screenshot={out}", (tmp / "render.html").as_uri()],
            check=True, capture_output=True,
        )
        return Image.open(out).convert("RGB").copy()


def load_masters():
    """Square master: logo_square.svg rendered sharp if present, else logo_square.png.
    Rounded master: the square master with logo_rounded.png's corner shape applied."""
    svg = SRC / "logo_square.svg"
    square = render_svg(svg) if svg.exists() else Image.open(SRC / "logo_square.png").convert("RGB")
    rounded_src = Image.open(SRC / "logo_rounded.png").convert("RGBA")
    if rounded_src.width >= square.width:
        return square, rounded_src
    mask = rounded_src.split()[3].resize(square.size, Image.LANCZOS)
    rounded = square.convert("RGBA")
    rounded.putalpha(mask)
    return square, rounded


def main():
    square, rounded = load_masters()
    OUT.mkdir(parents=True, exist_ok=True)
    square.save(OUT / f"logo_square_{square.width}.png")
    rounded.save(OUT / f"logo_rounded_{rounded.width}.png")

    # In-app logo (rounded corners are in the image itself). 512px covers the 82pt splash logo at 3x.
    resize(rounded, min(512, rounded.width)).save(ROOT / "assets" / "logo.png", optimize=True)

    # iOS: full-bleed square, no alpha; iOS applies its own corner mask.
    master = square if square.width >= 1024 else resize(square, 1024)
    for item in json.loads((IOS / "Contents.json").read_text())["images"]:
        pt = float(item["size"].split("x")[0])
        n = int(item["scale"].rstrip("x"))
        resize(master, round(pt * n)).save(IOS / item["filename"])

    # Play Store listing icon (512px, Play applies its own mask).
    resize(master, 512).save(OUT / "play_store_icon_512.png")

    fg, mono = adaptive_layers(square)
    fg.save(OUT / "adaptive_foreground_432.png")
    mono.save(OUT / "adaptive_monochrome_432.png")

    for name, d in DENSITIES.items():
        folder = RES / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        # Legacy icon for Android < 8.
        resize(rounded, round(48 * d)).save(folder / "launcher_icon.png")
        resize(fg, round(108 * d)).save(folder / "launcher_icon_foreground.png")
        resize(mono, round(108 * d)).save(folder / "launcher_icon_monochrome.png")
        # Pre-Android-12 launch screen logo (a <bitmap> can't point at an adaptive icon).
        dfolder = RES / f"drawable-{name}"
        dfolder.mkdir(exist_ok=True)
        resize(rounded, round(96 * d)).save(dfolder / "splash_logo.png")

    splash_icons(rounded)
    print("Generated in-app logo, iOS icons, Android icons/splash logo and", OUT.relative_to(ROOT))


SPLASH_DP = 288  # Android 12+ splash icon canvas (a 192dp circle of it is visible)
SPLASH_TILE_DP = 144  # rounded tile; its rounded corners stay inside the 192dp visible circle


def splash_icons(rounded):
    """Android 12+ splash icon: the rounded tile centred on a transparent 288dp canvas.

    The system clips the icon to an OEM-chosen mask (circle on Pixel, plain square on
    some devices). A full-bleed blue icon therefore showed square corners on those
    devices; drawing the tile's own rounded corners on transparency makes the shape the
    same everywhere, whatever the mask."""
    canvas_px = round(SPLASH_DP * 4)
    tile_px = round(SPLASH_TILE_DP * 4)
    big = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    offset = (canvas_px - tile_px) // 2
    big.alpha_composite(resize(rounded.convert("RGBA"), tile_px), (offset, offset))
    for name, d in DENSITIES.items():
        folder = RES / f"drawable-{name}"
        folder.mkdir(exist_ok=True)
        resize(big, round(SPLASH_DP * d)).save(folder / "splash_icon.png", optimize=True)


if __name__ == "__main__":
    main()
