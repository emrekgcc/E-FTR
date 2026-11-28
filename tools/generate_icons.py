"""E-FTR hareket simgesini platform boyutlarında üretir."""
import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "apps" / "eftr"
BACKGROUND = "#156b60"
FOREGROUND = "#f4f7f5"
image = Image.new("RGB", (1024, 1024), BACKGROUND)
draw = ImageDraw.Draw(image)
draw.ellipse((470, 185, 590, 305), fill=FOREGROUND)


def stroke(points):
    draw.line(points, fill=FOREGROUND, width=72, joint="curve")
    for x, y in (points[0], points[-1]):
        draw.ellipse((x - 36, y - 36, x + 36, y + 36), fill=FOREGROUND)


curve = []
for step in range(101):
    t = step / 100
    curve.append(((1-t)**2*270 + 2*(1-t)*t*470 + t*t*790,
                  (1-t)**2*430 + 2*(1-t)*t*640 + t*t*365))
stroke(curve)
stroke([(505, 460), (470, 650)])
stroke([(470, 650), (290, 840)])
stroke([(470, 650), (760, 790)])
icon = APP / "windows" / "runner" / "resources" / "app_icon.ico"
image.save(icon, sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    target = APP / "android" / "app" / "src" / "main" / "res" / f"mipmap-{density}" / "ic_launcher.png"
    image.resize((size, size), Image.Resampling.LANCZOS).save(target)
ios = APP / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
for entry in json.loads((ios / "Contents.json").read_text(encoding="utf-8"))["images"]:
    if "filename" in entry:
        size = round(float(entry["size"].split("x")[0]) * float(entry["scale"].removesuffix("x")))
        image.resize((size, size), Image.Resampling.LANCZOS).save(ios / entry["filename"])
print("Windows, Android ve iOS simgeleri üretildi.")
