"""Refresh PDF text outlines from the bundled Inter font (requires fonttools)."""
import json
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen
root=Path(__file__).resolve().parent.parent
path=root/'assets/fonts/score_glyph_paths.json'
data=json.loads(path.read_text(encoding='utf-8'))
font=TTFont(root/'assets/fonts/InterVariable.ttf')
glyphs=font.getGlyphSet();cmap=font.getBestCmap()
output={}
for code in [*range(32,127),*range(0x400,0x500)]:
    if code not in cmap: continue
    glyph=glyphs[cmap[code]]
    pen=SVGPathPen(glyphs)
    glyph.draw(TransformPen(pen,(1,0,0,-1,0,0)))
    bounds=BoundsPen(glyphs)
    glyph.draw(TransformPen(bounds,(1,0,0,-1,0,0)))
    output[format(code,'x')]={'advance':glyph.width,'path':pen.getCommands(),'bbox':bounds.bounds or [0,0,0,0]}
data['inter']={'unitsPerEm':font['head'].unitsPerEm,'ascender':font['hhea'].ascent,'descender':font['hhea'].descent,'glyphs':output}
path.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
