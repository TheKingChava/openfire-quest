#!/usr/bin/env python3
"""Generate the shared Quest controller diagram and guide tables from data/quest_controls.json."""

import argparse
import io
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
DATA = json.loads((ROOT / "data" / "quest_controls.json").read_text(encoding="utf-8"))
DIAGRAM = ROOT / "assets" / "quest_controls.png"
GUIDE = ROOT / "docs" / "QUEST.md"
START = "<!-- quest-controls:start -->"
END = "<!-- quest-controls:end -->"


def diagram():
    image = Image.new("RGB", (1600, 740), "#141b25")
    render = Image.open(ROOT / "tools" / "quest-controller-models" / "controllers.png").convert("RGBA")
    boxes = {"left": ((250, 330, 465, 720), (420, 100)),
             "right": ((735, 330, 950, 720), (890, 100))}
    for box, origin in boxes.values():
        model = render.crop(box).resize((290, 526), Image.Resampling.LANCZOS)
        image.paste(model, origin, model)
    anchors = json.loads((ROOT / "tools" / "quest-controller-models" / "anchors.json").read_text(encoding="utf-8"))
    for side, (box, origin) in boxes.items():
        for control, point in anchors[side].items():
            anchors[side][control] = (round(origin[0] + (point[0] - box[0]) * 290 / 215),
                                      round(origin[1] + (point[1] - box[1]) * 526 / 390))
    draw = ImageDraw.Draw(image)
    font = str(ROOT / "assets" / "fonts" / "Oswald.ttf")
    heading = ImageFont.truetype(font, 30)
    key = ImageFont.truetype(font, 26)
    small = ImageFont.truetype(font, 21)
    white, blue, line = "#f4f6f7", "#9edbff", "#8dabc0"

    def callout(side, y, title, action, points):
        start = 25 if side == "left" else 1300
        draw.text((start, y), title, font=key, fill=blue)
        draw.text((start, y + 31), action, font=small, fill=white)
        draw.line(points, fill=line, width=2)

    def dashed(points):
        for a, b in zip(points, points[1:]):
            length = math.dist(a, b)
            for start in range(0, int(length), 14):
                end = min(start + 8, length)
                segment = [(a[0] + (b[0] - a[0]) * t / length,
                            a[1] + (b[1] - a[1]) * t / length) for t in (start, end)]
                draw.line(segment, fill=line, width=2)

    draw.text((445, 27), "LEFT TOUCH PLUS", font=heading, fill=white)
    draw.text((915, 27), "RIGHT TOUCH PLUS", font=heading, fill=white)
    left = DATA["diagram"][:5]
    right = DATA["diagram"][5:]
    for x, row, points in [
        (25, left[0], [(250, 110), (395, 110), (565, 120)]),
        (1300, right[0], [(1280, 110), (1205, 110), (1035, 120)]),
    ]:
        draw.text((x, 75), row[0], fill=blue, font=key)
        draw.text((x, 106), row[1], fill=white, font=small)
        draw.text((x, 131), "(on the back)", fill=white, font=small)
        dashed(points)
    for y, row, points in [
        (180, left[2], [(250, 200), (410, 200), (494, 222)]),
        (270, ("Menu", "System button"), [(250, 290), (410, 290), (474, 289)]),
    ]:
        callout("left", y, row[0], row[1], points)
    for y, row, points in [
        (180, right[2], [(1280, 200), (1190, 200), (1106, 222)]),
        (270, ("Meta", "System button"), [(1280, 290), (1190, 290), (1126, 289)]),
    ]:
        callout("right", y, row[0], row[1], points)
    draw.text((752, 160), "Y / B", fill=blue, font=key)
    draw.text((740, 186), left[4][1], fill=white, font=small)
    draw.line([(735, 216), (618, 230)], fill=line, width=2)
    draw.line([(865, 216), (982, 230)], fill=line, width=2)
    draw.text((742, 260), left[3][0] + ": " + left[3][1], fill=blue, font=small)
    draw.text((742, 283), right[3][0] + ": " + right[3][1], fill=blue, font=small)
    draw.line([(735, 272), (575, 282)], fill=line, width=2)
    draw.line([(865, 295), (1025, 282)], fill=line, width=2)
    draw.text((770, 375), "Grips", fill=blue, font=key)
    draw.text((735, 406), left[1][1], fill=white, font=small)
    for side, start in [("left", (725, 405)), ("right", (875, 405))]:
        point = anchors[side]["squeeze"]
        draw.line([start, (point[0], point[1] + 14)], fill=line, width=2)
    out = io.BytesIO()
    image.save(out, format="PNG", optimize=True)
    return out.getvalue()


def tables():
    blocks = []
    for section in DATA["sections"]:
        blocks.extend(["### " + section["title"], "", "| Control | Action |", "| --- | --- |"])
        blocks.extend(f"| {control} | {action} |" for control, action in section["rows"])
        blocks.append("")
    return "\n".join(blocks)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    guide = GUIDE.read_text(encoding="utf-8")
    before, remainder = guide.split(START, 1)
    _, after = remainder.split(END, 1)
    expected = before + START + "\n\n" + tables() + "\n" + END + after
    expected_diagram = diagram()
    if args.check:
        if guide != expected or not DIAGRAM.exists() or DIAGRAM.read_bytes() != expected_diagram:
            raise SystemExit("Quest controls need regeneration")
    else:
        GUIDE.write_text(expected, encoding="utf-8", newline="\n")
        DIAGRAM.write_bytes(expected_diagram)


if __name__ == "__main__":
    main()
