"""Center the existing CustomIcons glyphs and append Bluesky (fonttools==4.61.1).

Source: https://bsky.social/about/brand-assets/butterfly/bluesky_media_kit_logo_transparent_4.svg
Run with the pinned FontTools in a temporary environment:
    python assets/icons/add_bluesky.py /path/to/baseline/CustomIcons.ttf
"""

import argparse
import json
from pathlib import Path
from xml.etree import ElementTree

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path
from fontTools.ttLib import TTFont


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline_font", type=Path)
    args = parser.parse_args()
    icons = Path(__file__).resolve().parent
    config_file = icons / "config.json"
    config = json.loads(config_file.read_text())
    units = config["units_per_em"]
    ascent = config["ascent"]
    name, codepoint = "bluesky", 0xE802

    source = ElementTree.parse(icons / "bluesky.svg").getroot()
    _, _, width, height = map(float, source.attrib["viewBox"].split())
    outline = source.find("{http://www.w3.org/2000/svg}path")
    if outline is None:
        parser.error("The Bluesky SVG must contain the butterfly path")
    path = outline.attrib["d"]
    # Match GitHub's roughly 5/6 em width without changing the aspect ratio.
    scale = (units * 5 / 6) / width
    x = (units - width * scale) / 2
    y = (units - height * scale) / 2

    font = TTFont(args.baseline_font, recalcTimestamp=False)
    if name in font.getGlyphOrder() or any(
        codepoint in table.cmap for table in font["cmap"].tables
    ):
        parser.error("Provide a baseline CustomIcons font without the Bluesky glyph")

    # The outlines are already centered, but the baseline's zero side bearings
    # make renderers shift the artwork to the left edge of the advance.
    for existing in ("github", "linkedin"):
        glyph = font["glyf"][existing]
        glyph.recalcBounds(font["glyf"])
        advance, _ = font["hmtx"][existing]
        font["hmtx"][existing] = advance, glyph.xMin

    glyph_pen = TTGlyphPen(None)
    quadratic_pen = Cu2QuPen(glyph_pen, max_err=0.25, reverse_direction=True)
    font_transform = (scale, 0, 0, -scale, x, ascent - y)
    parse_path(path, TransformPen(quadratic_pen, font_transform))
    glyph = glyph_pen.glyph()
    glyph.recalcBounds(font["glyf"])
    font.setGlyphOrder([*font.getGlyphOrder(), name])
    font["glyf"][name] = glyph
    font["hmtx"].metrics[name] = units, glyph.xMin
    for table in font["cmap"].tables:
        if table.isUnicode():
            table.cmap[codepoint] = name

    svg_pen = SVGPathPen(
        None, ntos=lambda value: f"{value:.3f}".rstrip("0").rstrip(".")
    )
    parse_path(path, TransformPen(svg_pen, (scale, 0, 0, scale, x, y)))
    config["glyphs"] = [entry for entry in config["glyphs"] if entry["css"] != name]
    config["glyphs"].append(
        {
            "uid": "54f2f928a6c2523d92caaf9d79685dc65",
            "css": name,
            "code": codepoint,
            "src": "custom_icons",
            "selected": True,
            "svg": {"path": svg_pen.getCommands(), "width": units},
            "search": [name],
        }
    )
    font.save(icons.parent / "fonts" / "CustomIcons.ttf")
    config_file.write_text(json.dumps(config, indent=2) + "\n")


if __name__ == "__main__":
    main()
