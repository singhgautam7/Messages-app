"""Builds assets/fonts/MsgIcons.ttf: glyphs of the design's boards that Flutter's icon set lacks. Needs fontTools.
Paths are Material Symbols (Apache 2.0), viewBox "0 -960 960 960", so y only has to be turned round."""
import re, pathlib
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

root = pathlib.Path(__file__).resolve().parents[2]
board = (root / 'specs/design/Messages-design/boards/ChipGov.dc.html').read_text()
# The glyph before the words "New message".
edit = re.findall(r'<path d="([^"]+)"', board[:board.index('New message</button>')])[-1]
glyphs = {'.notdef': '', 'edit_square': edit}

def draw(d):
    pen = TTGlyphPen(None)
    if d: parse_path(d, TransformPen(pen, (1, 0, 0, -1, 0, 0)))
    return pen.glyph()

fb = FontBuilder(960, isTTF=True)
fb.setupGlyphOrder(list(glyphs))
fb.setupCharacterMap({0xE000: 'edit_square'})
fb.setupGlyf({n: draw(d) for n, d in glyphs.items()})
fb.setupHorizontalMetrics({n: (960, 0) for n in glyphs})
fb.setupHorizontalHeader(ascent=960, descent=0)
fb.setupNameTable({'familyName': 'MsgIcons', 'styleName': 'Regular'})
fb.setupOS2(sTypoAscender=960, sTypoDescender=0, usWinAscent=960, usWinDescent=0)
fb.setupPost()
fb.save(root / 'assets/fonts/MsgIcons.ttf')
