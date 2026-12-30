"""Glyphs of apps that shipped a family icon before they were registered here.

kartka, leetcode-guard and todoImplementer each drew their icon by hand in the
family style and committed it with no registry entry, so the generator could
not regenerate them. Each fragment below is ported verbatim from that app's
``assets/icon/icon_foreground.svg``, with only the hand-applied transform and
stroke width dropped (the renderer refits every fragment) and the literal
accent replaced by the marker, so regenerating changes nothing visible.
"""

from __future__ import annotations

# A document with a folded corner over a split lower panel -- kartka, a
# character sheet: the sheet itself. From ~/src/kartka/assets/icon.
#
# Geometry: page x=320..704, y=256..768 with the corner cut at (576,256) ->
# (704,384); the fold is a filled triangle. The lower panel starts at y=544
# and splits at x=464, so the smallest cell is 144x224 on the centreline,
# far clear of MIN_NEGATIVE_SPACE=36.
_DOCUMENT_SPLIT = """\
    <path d="M 320 256 L 576 256 L 704 384 L 704 768 L 320 768 Z"/>
    <path fill="{{ACCENT}}" d="M 576 256 L 576 384 L 704 384 Z"/>
    <path d="M 320 544 L 704 544"/>
    <path d="M 464 544 L 464 768"/>"""

# ``</>`` code brackets -- leetcode-guard, which gates on solving a LeetCode
# problem: the code being written. From ~/src/leetcode-guard/app/assets/icon.
#
# Geometry: chevrons from x=208 / x=816 to their tips at x=352 / x=672, height
# y=344..680, with the slash x=472..552 between them; 120px between a chevron
# and the slash at mid-height.
_CODE_BRACKETS = """\
    <path d="M 352 344 L 208 512 L 352 680"/>
    <path d="M 672 344 L 816 512 L 672 680"/>
    <path d="M 552 344 L 472 680"/>"""

# A screen holding a tick and a play triangle -- todoImplementer, which drives
# backlog items through to done: the item run and ticked off. From
# ~/src/todoImplementer/app/assets/icon.
#
# Geometry: rounded screen x=208..816, y=272..752, corner r=72; tick
# (345,525)->(410,590)->(515,465); filled play triangle x=615..712,
# y=430..610. The tick and the triangle sit 100px apart.
_SCREEN_TICK_PLAY = """\
    <path d="M 280 272 L 744 272 A 72 72 0 0 1 816 344 L 816 680 \
A 72 72 0 0 1 744 752 L 280 752 A 72 72 0 0 1 208 680 L 208 344 \
A 72 72 0 0 1 280 272 Z"/>
    <path d="M 345 525 L 410 590 L 515 465"/>
    <path fill="{{ACCENT}}" stroke="none" d="M 615 430 L 712 520 L 615 610 Z"/>"""

# A tick in a rounded square -- logo-review, where each logo candidate gets
# judged: the approving check mark (kuhy's pick, 2026-11-20).
#
# Geometry: rounded square x=232..792, y=232..792, corner r=96; tick
# (368,520)->(468,620)->(656,412). Tick ends sit 136px (centrelines) from the
# walls: 64px of ink gap, ~55px after the fit shrinks the glyph (~0.87), clear
# of MIN_NEGATIVE_SPACE=36.
_SQUARE_TICK = """\
    <path d="M 328 232 L 696 232 A 96 96 0 0 1 792 328 L 792 696 \
A 96 96 0 0 1 696 792 L 328 792 A 96 96 0 0 1 232 696 L 232 328 \
A 96 96 0 0 1 328 232 Z"/>
    <path d="M 368 520 L 468 620 L 656 412"/>"""

# A tick dropping into an open tray -- universal-todo-lock's phone app, which
# collects what every other app wants done: the in-tray, and the tick that
# empties it.
#
# Geometry: tray walls x=216 and x=808 from y=560 down to a floor at y=808,
# corner r=72; tick (352,424)->(484,556)->(724,264). The tick's foot is 252px
# (centrelines) over the floor and its arms at least 136px from the walls.
_TRAY_TICK = """\
    <path d="M 216 560 L 216 736 A 72 72 0 0 0 288 808 L 736 808 \
A 72 72 0 0 0 808 736 L 808 560"/>
    <path d="M 352 424 L 484 556 L 724 264"/>"""

# A play triangle over a progress bar -- mpv-watch-tracker, which notes how much
# of each video was played: the video, and how far it got.
#
# Geometry: triangle (392,232), (392,584), (696,408), its corners rounded by the
# stroke; bar x=232..792 at y=776 with a filled knob r=92 at x=596. The knob's
# top is 64px of ink gap under the triangle's foot.
_PLAY_PROGRESS = """\
    <path fill="{{ACCENT}}" d="M 392 232 L 392 584 L 696 408 Z"/>
    <path d="M 232 776 L 792 776"/>
    <circle fill="{{ACCENT}}" stroke="none" cx="596" cy="776" r="92"/>"""
