"""Sinh bộ nhận diện ScanD V3 (Nova) dạng SVG rồi render PNG bằng Chrome headless.

Chạy:  python scripts/build_logo_v3.py
Kết quả: assets/ScanD-V3/*.svg và assets/branding/*.png
"""
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SVG_DIR = os.path.join(ROOT, "assets", "ScanD-V3")
OUT = os.path.join(ROOT, "assets", "branding")
FONT = os.path.join(ROOT, "assets", "fonts", "BeVietnamPro-Bold.ttf").replace("\\", "/")

CHROME_CANDIDATES = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    "google-chrome",
    "chromium",
]

DEFS = """
<defs>
  <radialGradient id="bg" cx="28%" cy="18%" r="100%">
    <stop offset="0" stop-color="#1C2360"/>
    <stop offset="0.5" stop-color="#0A0E26"/>
    <stop offset="1" stop-color="#04050C"/>
  </radialGradient>
  <radialGradient id="glowM" cx="88%" cy="92%" r="62%">
    <stop offset="0" stop-color="#FF4FD8" stop-opacity="0.42"/>
    <stop offset="1" stop-color="#FF4FD8" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="glowC" cx="10%" cy="6%" r="55%">
    <stop offset="0" stop-color="#2EE6F6" stop-opacity="0.30"/>
    <stop offset="1" stop-color="#2EE6F6" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="aurora" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#2EE6F6"/>
    <stop offset="0.5" stop-color="#7C5CFF"/>
    <stop offset="1" stop-color="#FF4FD8"/>
  </linearGradient>
  <linearGradient id="dGrad" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#FFFFFF"/>
    <stop offset="1" stop-color="#C8D6FF"/>
  </linearGradient>
  <linearGradient id="scan" x1="0" y1="0" x2="1" y2="0">
    <stop offset="0" stop-color="#2EE6F6" stop-opacity="0"/>
    <stop offset="0.2" stop-color="#2EE6F6"/>
    <stop offset="0.5" stop-color="#FFFFFF"/>
    <stop offset="0.8" stop-color="#2EE6F6"/>
    <stop offset="1" stop-color="#2EE6F6" stop-opacity="0"/>
  </linearGradient>
  <radialGradient id="beam" cx="50%" cy="100%" r="60%" fx="50%" fy="100%">
    <stop offset="0" stop-color="#2EE6F6" stop-opacity="0.32"/>
    <stop offset="1" stop-color="#2EE6F6" stop-opacity="0"/>
  </radialGradient>
  <filter id="glow" x="-30%" y="-30%" width="160%" height="160%">
    <feGaussianBlur stdDeviation="22"/>
  </filter>
  <filter id="glowSoft" x="-30%" y="-30%" width="160%" height="160%">
    <feGaussianBlur stdDeviation="10"/>
  </filter>
</defs>
"""

BRACKETS = (
    "M196 346 V236 a40 40 0 0 1 40 -40 H346 "
    "M678 196 H788 a40 40 0 0 1 40 40 V346 "
    "M828 678 V788 a40 40 0 0 1 -40 40 H678 "
    "M346 828 H236 a40 40 0 0 1 -40 -40 V678"
)
D_PATH = "M382 362 V662 M382 362 H492 a150 150 0 0 1 0 300 H382"


def mark(background: bool = True, grid: bool = True) -> str:
    """Biểu tượng ScanD V3 trên khung 1024x1024."""
    parts = []
    if background:
        parts.append('<rect width="1024" height="1024" fill="url(#bg)"/>')
        parts.append('<rect width="1024" height="1024" fill="url(#glowC)"/>')
        parts.append('<rect width="1024" height="1024" fill="url(#glowM)"/>')
        if grid:
            lines = []
            for i in range(1, 8):
                v = i * 128
                lines.append(f'<line x1="{v}" y1="0" x2="{v}" y2="1024"/>')
                lines.append(f'<line x1="0" y1="{v}" x2="1024" y2="{v}"/>')
            parts.append(
                '<g stroke="#FFFFFF" stroke-opacity="0.035" stroke-width="2">'
                + "".join(lines)
                + "</g>"
            )
    # Vầng sáng neon dưới khung
    parts.append(
        f'<path d="{BRACKETS}" fill="none" stroke="url(#aurora)" stroke-width="64" '
        'stroke-linecap="round" stroke-linejoin="round" opacity="0.65" filter="url(#glow)"/>'
    )
    parts.append(
        f'<path d="{BRACKETS}" fill="none" stroke="url(#aurora)" stroke-width="56" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
    )
    # Chữ D
    parts.append(
        f'<path d="{D_PATH}" fill="none" stroke="#9FB4FF" stroke-width="72" '
        'stroke-linecap="round" stroke-linejoin="round" opacity="0.35" filter="url(#glowSoft)"/>'
    )
    parts.append(
        f'<path d="{D_PATH}" fill="none" stroke="url(#dGrad)" stroke-width="64" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
    )
    # Vạch laser
    parts.append(
        '<rect x="150" y="494" width="724" height="36" rx="18" fill="#2EE6F6" '
        'opacity="0.8" filter="url(#glow)"/>'
    )
    parts.append('<rect x="170" y="502" width="684" height="20" rx="10" fill="url(#scan)"/>')
    return "".join(parts)


def svg(body: str, w: int = 1024, h: int = 1024, vb: str = "0 0 1024 1024") -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{vb}">'
        f"{DEFS}{body}</svg>"
    )


def wordmark_svg() -> str:
    # Mark + chữ "ScanD" cho nền tối (2400x800)
    body = (
        '<g transform="translate(40 40) scale(0.703)">'
        '<clipPath id="r"><rect width="1024" height="1024" rx="230"/></clipPath>'
        f'<g clip-path="url(#r)">{mark()}</g></g>'
        '<style>@font-face{font-family:BVP;src:url("file:///' + FONT + '");}</style>'
        '<text x="840" y="520" font-family="BVP" font-weight="700" font-size="400" '
        'letter-spacing="-8" fill="#F1F4FF">Scan<tspan fill="url(#aurora)">D</tspan></text>'
        '<text x="852" y="660" font-family="BVP" font-weight="700" font-size="88" '
        'letter-spacing="14" fill="#9AA4C4">AI DOCUMENT SCANNER</text>'
    )
    return svg(body, 2400, 800, "0 0 2400 800")


def find_chrome() -> str:
    for c in CHROME_CANDIDATES:
        if os.path.isabs(c) and os.path.exists(c):
            return c
        if not os.path.isabs(c) and shutil.which(c):
            return shutil.which(c)
    sys.exit("Không tìm thấy Chrome/Edge để render SVG")


def render(svg_text: str, out_png: str, w: int, h: int) -> None:
    chrome = find_chrome()
    with tempfile.TemporaryDirectory() as tmp:
        html = os.path.join(tmp, "page.html")
        with open(html, "w", encoding="utf-8") as f:
            f.write(
                "<!DOCTYPE html><html><head><style>html,body{margin:0;background:transparent}"
                "svg{display:block}</style></head><body>" + svg_text + "</body></html>"
            )
        shot = os.path.join(tmp, "shot.png")
        subprocess.run(
            [
                chrome,
                "--headless=new",
                "--disable-gpu",
                "--hide-scrollbars",
                "--allow-file-access-from-files",
                "--force-device-scale-factor=1",
                "--default-background-color=00000000",
                f"--window-size={w},{h}",
                f"--screenshot={shot}",
                "file:///" + html.replace("\\", "/"),
            ],
            check=True,
            capture_output=True,
            timeout=60,
        )
        Image.open(shot).convert("RGBA").crop((0, 0, w, h)).save(out_png)


def main() -> None:
    os.makedirs(SVG_DIR, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)

    files = {
        "ScanD-V3-icon.svg": svg(mark()),
        "ScanD-V3-mark-transparent.svg": svg(mark(background=False)),
        "ScanD-V3-adaptive-bg.svg": svg(
            '<rect width="1024" height="1024" fill="url(#bg)"/>'
            '<rect width="1024" height="1024" fill="url(#glowC)"/>'
            '<rect width="1024" height="1024" fill="url(#glowM)"/>'
        ),
        "ScanD-V3-logo-on-dark.svg": wordmark_svg(),
    }
    for name, text in files.items():
        with open(os.path.join(SVG_DIR, name), "w", encoding="utf-8") as f:
            f.write(text)

    # 1) Icon app vuông full-bleed (iOS tự bo góc)
    render(files["ScanD-V3-icon.svg"], os.path.join(OUT, "scand_icon.png"), 1024, 1024)

    # 2) Icon bo góc dùng trong README / AltStore
    icon = Image.open(os.path.join(OUT, "scand_icon.png"))
    mask = Image.new("L", icon.size, 0)
    from PIL import ImageDraw

    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 1023, 1023), radius=230, fill=255)
    rounded = Image.new("RGBA", icon.size, (0, 0, 0, 0))
    rounded.paste(icon, (0, 0), mask)
    rounded.save(os.path.join(OUT, "scand_icon_rounded.png"))

    # 3) Adaptive icon Android: nền gradient + foreground trong suốt (vùng an toàn 66%)
    render(files["ScanD-V3-adaptive-bg.svg"], os.path.join(OUT, "scand_adaptive_bg.png"), 1024, 1024)
    mark_png = os.path.join(tempfile.gettempdir(), "scand_mark_full.png")
    render(files["ScanD-V3-mark-transparent.svg"], mark_png, 1024, 1024)
    mk = Image.open(mark_png)

    def centered(canvas: int, size: int, name: str) -> None:
        c = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
        m = mk.resize((size, size), Image.LANCZOS)
        o = (canvas - size) // 2
        c.alpha_composite(m, (o, o))
        c.save(os.path.join(OUT, name))

    centered(1024, 700, "scand_foreground.png")
    # 4) Splash gốc (nền tối đặt bởi flutter_native_splash)
    centered(768, 560, "scand_splash.png")
    # 5) Splash Android 12+ (bị mask tròn ~2/3)
    centered(1152, 720, "scand_splash_android12.png")
    # 6) Logo ngang trên nền tối
    render(files["ScanD-V3-logo-on-dark.svg"], os.path.join(OUT, "scand_logo_on_dark.png"), 2400, 800)

    for n in sorted(os.listdir(OUT)):
        print(n, os.path.getsize(os.path.join(OUT, n)))


if __name__ == "__main__":
    main()
