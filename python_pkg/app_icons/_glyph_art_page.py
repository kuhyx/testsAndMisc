"""SVG fragments added after the other art modules filled up.

Split off for the 250-line cap; :mod:`glyphs` imports from every art module,
so which file a glyph lives in carries no meaning.
"""

from __future__ import annotations

# A comic page with a dog-eared corner -- kartka, a manga reader ("kartka" is
# Polish for a sheet of paper / a page). The chamfered sheet says "page"; the
# panel lines say "comic", which keeps it apart from ``open-book`` (a novel)
# and ``receipt-split`` (a slip with holes).
#
# Geometry, ink x=284..740, y=220..804 (stroke 72):
#   sheet   x=320..704, y=256..768, top-right corner cut from (576,256) to
#           (704,384). The far corner (320,768) sets the ink radius
#           (sqrt(192^2+256^2) + 36 = 356), so the fit scales to ~0.955.
#   fold    the cut-off triangle, FILLED: stroked, its interior would be
#           under MIN_NEGATIVE_SPACE and fill in unevenly at 48dp, so it is
#           solid on purpose and reads as the folded-over flap.
#   panels  a full-width gutter at y=544 and a vertical gutter at x=464
#           below it: three panels. Smallest cell is the bottom-left one,
#           (464-320) - 72 = 72px wide, ~69px after the fit, clear of
#           MIN_NEGATIVE_SPACE=36 (tests/test_registry.py measures it).
_COMIC_PAGE = """\
    <path d="M 320 256 L 576 256 L 704 384 L 704 768 L 320 768 Z"/>
    <path fill="{{ACCENT}}" d="M 576 256 L 576 384 L 704 384 Z"/>
    <path d="M 320 544 L 704 544"/>
    <path d="M 464 544 L 464 768"/>"""
