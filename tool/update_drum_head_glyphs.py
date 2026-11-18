"""Add the three bundled Bravura drum-head outlines used by screen/PDF.

Requires fonttools; a workspace-local install in build/font-tools is supported.
Existing font outlines are preserved verbatim.
"""
import json
import sys
from pathlib import Path
root = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(root / 'build/font-tools'))
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

path = root / 'assets/fonts/score_glyph_paths.json'
data = json.loads(path.read_text(encoding='utf-8'))
font = TTFont(root / 'assets/fonts/Bravura.otf')
glyphs = font.getGlyphSet()
cmap = font.getBestCmap()
for code in (0xE0F7, 0xE0F8, 0xE0F9):
    glyph = glyphs[cmap[code]]
    pen, bounds = SVGPathPen(glyphs), BoundsPen(glyphs)
    glyph.draw(TransformPen(pen, (1,0,0,-1,0,0)))
    glyph.draw(TransformPen(bounds, (1,0,0,-1,0,0)))
    data['bravura']['glyphs'][format(code,'x')] = {
        'advance': glyph.width, 'path': pen.getCommands(), 'bbox': bounds.bounds,
    }
path.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
