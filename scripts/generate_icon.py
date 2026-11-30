#!/usr/bin/env python3
"""Generate the 1024x1024 app icon PNG at build time.

The icon PNG is binary, so it is not pushed through the GitHub snapshot
push (UTF-8 only). CI runs this script before building instead.
"""
from PIL import Image, ImageDraw

size = 1024
img = Image.new("RGB", (size, size), (37, 99, 235))
d = ImageDraw.Draw(img)
d.ellipse([140, 140, 884, 884], fill=(59, 130, 246))
d.ellipse([472, 250, 552, 330], fill=(255, 255, 255))
d.pieslice([312, 280, 712, 680], start=180, end=360, fill=(255, 255, 255))
d.rectangle([312, 480, 712, 640], fill=(255, 255, 255))
d.polygon([(272, 640), (752, 640), (712, 700), (312, 700)], fill=(255, 255, 255))
d.ellipse([462, 690, 562, 790], fill=(255, 255, 255))
d.arc([210, 330, 390, 510], start=110, end=250, fill=(191, 219, 254), width=28)
d.arc([634, 330, 814, 510], start=290, end=70, fill=(191, 219, 254), width=28)

out = "DailyReminder/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
img.save(out, "PNG")
print(f"Wrote {out} {img.size}")
