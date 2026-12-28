"""Third batch of SVG path fragments, continued from :mod:`_glyph_art_more`.

Split off purely to keep every glyph module under the 250-line cap; which file
a glyph lives in carries no meaning. :mod:`glyphs` imports from all three.
"""

from __future__ import annotations

# A lightbulb -- tutor, "learn any subject": the idea arriving. Filled bulb
# over two stroked screw-base bars. Filled rather than outlined because the
# filled bulb still reads as a bulb at 48dp, while the outline's 56px neck
# opening closes up to a speck there. ``open-book`` (book_guard_app) was the
# other obvious "learning" glyph and is taken.
#
# Geometry, ink inside SAFE_BOX (y=256..816 = 560 tall, x=326..698 = 372 wide):
#   bulb   circle r=150 about (512,442), tapering on cubics to a 128-wide neck
#          at y=556, closed across the neck; fill + family stroke, so the ink
#          reaches 36px past the centreline (top y=256, neck y=592).
#   base   bar x=440..584 at y=668 (ink 632..704) and a shorter tip bar
#          x=480..544 at y=780 (ink 744..816). Gaps neck->bar and bar->tip
#          are both 40px, clear of MIN_NEGATIVE_SPACE=36.
_LIGHTBULB = """\
    <path fill="{{ACCENT}}" d="M 448 556 C 448 510 362 500 362 442 \
A 150 150 0 0 1 662 442 C 662 500 576 510 576 556 Z"/>
    <path d="M 440 668 L 584 668"/>
    <path d="M 480 780 L 544 780"/>"""

# Headphones -- tunedeck, a music player: the listening itself. A stroked
# headband over two filled ear cups. The music note (``note-ascender``) is
# lyricanki's, and a cassette's reels need more negative space than a 560px
# box leaves at the family stroke weight, so the ear cups carry the meaning.
#
# Geometry, ink inside SAFE_BOX (x=256..768 = 512 wide, y=308..736 = 428 tall):
#   band  semicircle r=216 about (512,560), so its ink tops out at y=308 and
#         its ends land at x=296 / x=728, buried inside the cups.
#   cups  filled rounded rects x=256..368 and x=656..768, y=520..736; the
#         288px gap between them is far clear of MIN_NEGATIVE_SPACE=36.
_HEADPHONES = """\
    <path d="M 296 560 A 216 216 0 0 1 728 560"/>
    <rect x="256" y="520" width="112" height="216" rx="40" \
fill="{{ACCENT}}" stroke="none"/>
    <rect x="656" y="520" width="112" height="216" rx="40" \
fill="{{ACCENT}}" stroke="none"/>"""

# A speech bubble with two text lines -- sufler, a prompter that reads the
# partner's lines aloud: the prompt being spoken. Ported verbatim from
# ~/src/sufler/assets/icon/icon_foreground.svg (commit 5d38160), drawn before
# the glyph was registered here; only its translate(0,-4) is dropped, since the
# renderer recentres every fragment anyway.
#
# Geometry, ink inside SAFE_BOX (x=260..764 = 504 wide, y=248..784 = 536 tall):
#   bubble rounded rect x=296..728, y=284..636, corner r=64, with a tail from
#          (480,636) down to a point at (360,748) and back up at x=384.
#   lines  x=408..616 at y=398 and a shorter x=408..520 at y=522. Gaps
#          bubble->line1, line1->line2 and line2->bubble are 42 / 52 / 42px,
#          clear of MIN_NEGATIVE_SPACE=36; the fit scales this glyph up
#          (authored ink radius 326 < 340), which only widens them.
_PROMPT_BUBBLE = """\
    <path d="M 360 284 L 664 284 A 64 64 0 0 1 728 348 L 728 572 \
A 64 64 0 0 1 664 636 L 480 636 L 360 748 L 384 636 L 360 636 \
A 64 64 0 0 1 296 572 L 296 348 A 64 64 0 0 1 360 284 Z"/>
    <path d="M 408 398 L 616 398"/>
    <path d="M 408 522 L 520 522"/>"""

# A camera -- macro-cam, which estimates a meal's macros from a photo: the
# photo being taken. Stroked body with a viewfinder hump over a stroked lens.
# The food itself is already taken (``shield-cutlery``, ``bowl-star``), so the
# camera carries the meaning.
#
# Geometry, ink x=220..804 (584 wide), y=236..788 (552 tall):
#   body  rounded rect x=256..768, y=336..752, corner r=64, with a hump
#         rising to y=272 between x=416..528. The corner arcs set the ink
#         radius (~360), so the fit shrinks the glyph to ~0.94.
#   lens  circle r=88 about (512,544). Centreline gaps lens->body are 120px
#         above and below, so after the ~0.94 fit the ink gap is ~41px, and
#         the lens hole is ~94px across: both clear of MIN_NEGATIVE_SPACE=36
#         at the FINAL scale (tests/test_registry.py measures it).
_CAMERA = """\
    <path d="M 320 336 L 384 336 L 416 272 L 528 272 L 560 336 L 704 336 \
A 64 64 0 0 1 768 400 L 768 688 A 64 64 0 0 1 704 752 L 320 752 \
A 64 64 0 0 1 256 688 L 256 400 A 64 64 0 0 1 320 336 Z"/>
    <circle cx="512" cy="544" r="88"/>"""

# A mahjong tile -- mahjong (com.kuhy.mahjong), the Riichi teaching game: one
# upright tile showing the one-of-circles dot. The game's own object, and no
# other family glyph is a tall rounded card with a single dot.
#
# Geometry, ink x=326..698 (372 wide), y=236..788 (552 tall):
#   tile  rounded rect x=362..662, y=272..752, corner r=56 (stroked).
#   dot   filled circle r=52 about (512,512). Ink gap dot->tile wall is
#         150-52-36 = 62px sideways: r=72 left 42px, which merged into the
#         wall at 48px (icon_qa px48), so the dot stays small.
_MAHJONG_TILE = """\
    <rect x="362" y="272" width="300" height="480" rx="56" ry="56"/>
    <circle fill="{{ACCENT}}" cx="512" cy="512" r="52"/>"""

# A gamepad with a record dot -- game-research, which records kuhy playing a
# reference game, then analyses the recording: the pad being played, the dot
# being captured. Filled silhouette (a stroked pad outline merges its d-pad
# and buttons into a blob at 48dp), with the d-pad and two buttons cut out as
# ``fill-rule="evenodd"`` holes, never painted in the background colour.
#
# Geometry, ink x=200..824 (624 wide), y=169..700 (531 tall):
#   dot   filled circle r=56 about (512,225); 59px of air above the pad body.
#   pad   body y=340..700 with two grips; the grip notch rises to y=620.
#   holes d-pad plus (arms 72 wide, 150 across) about (330,480); buttons
#         r=38 about (630,505) and (734,435): ink between them 49px, clear
#         of MIN_NEGATIVE_SPACE=36 (holes are big enough to survive 48dp).
_GAMEPAD_REC = """\
    <circle cx="512" cy="225" r="56" fill="{{ACCENT}}" stroke="none"/>
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" \
d="M 330 340 L 694 340 C 780 340 824 420 824 520 C 824 620 800 700 740 700 \
C 690 700 668 660 640 620 L 384 620 C 356 660 334 700 284 700 \
C 224 700 200 620 200 520 C 200 420 244 340 330 340 Z \
M 294 405 L 366 405 L 366 444 L 405 444 L 405 516 L 366 516 L 366 555 \
L 294 555 L 294 516 L 255 516 L 255 444 L 294 444 Z \
M 592 505 A 38 38 0 1 0 668 505 A 38 38 0 1 0 592 505 Z \
M 696 435 A 38 38 0 1 0 772 435 A 38 38 0 1 0 696 435 Z"/>"""

# A mitre seen from the front -- pielgrzymka, the photo of everybody at a
# monument of John Paul II.
#
# Geometry: stroked cap from the foot at y=830 to a tip at (512,150), widest
# (512) at y=500; the brow band is filled from y=716 down to the foot; a
# stroked cross stands above it, its arms 160 across at y=440.
_MITRE = """\
    <path d="M 324 830 L 256 500 Q 330 270 512 150 Q 694 270 768 500 L 700 830 Z"/>
    <path fill="{{ACCENT}}" d="M 300 716 L 724 716 L 700 830 L 324 830 Z"/>
    <path d="M 512 350 L 512 570 M 432 440 L 592 440"/>"""

# A film frame with a down arrow -- wsg-grabber, which downloads short videos
# and shows them one at a time. The perforations keep it apart from the other
# down arrows (dufs-cloud's cloud, app-store's bag).
#
# Geometry: filled frame x=176..848, y=232..792 (rx 64); all else is cut out as
# evenodd holes: three 72x88 perforations down each side and an arrow whose
# head is 272 wide. 64px of ink between a perforation and the head, 52px after
# the fit: clear of MIN_NEGATIVE_SPACE=36.
_FILM_DOWN = """\
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" d="\
M 240 232 L 784 232 A 64 64 0 0 1 848 296 L 848 728 A 64 64 0 0 1 784 792 \
L 240 792 A 64 64 0 0 1 176 728 L 176 296 A 64 64 0 0 1 240 232 Z \
M 240 300 h 72 v 88 h -72 Z M 240 468 h 72 v 88 h -72 Z \
M 240 636 h 72 v 88 h -72 Z M 712 300 h 72 v 88 h -72 Z \
M 712 468 h 72 v 88 h -72 Z M 712 636 h 72 v 88 h -72 Z \
M 464 328 L 560 328 L 560 508 L 648 508 L 512 688 L 376 508 L 464 508 Z"/>"""

# A phone holding a shell prompt -- claude-phone, the terminal that runs Claude
# Code on the phone. The bar stands below and to the right of the chevron: level
# with it there is no room, and straight below it the two read as a "greater or
# equal" sign.
#
# Geometry: stroked body x=318..706, y=238..786, r=74, so 316 wide inside; a
# chevron with its tip at (526,465) and a bar (512,647)->(594,647). Gaps after
# the fit: 39px from either to its wall, 51px between them.
_PHONE_PROMPT = """\
    <path d="M 392 238 L 632 238 A 74 74 0 0 1 706 312 L 706 712 \
A 74 74 0 0 1 632 786 L 392 786 A 74 74 0 0 1 318 712 L 318 312 \
A 74 74 0 0 1 392 238 Z"/>
    <path d="M 430 377 L 526 465 L 430 553"/>
    <path d="M 512 647 L 594 647"/>"""


# A bare pulse line -- the phone part of personal-activity-tracker, which records
# what happens on the phone all day. No screen round it: that is screen-pulse,
# the icon of pc-status.
#
# Geometry: one stroke, x=172..852; peak at y=272, trough at y=752.
_PULSE_LINE = """\
    <path d="M 172 512 L 312 512 L 424 272 L 600 752 L 712 512 L 852 512"/>"""
