"""Glyphs of the apps made after the lean-session switch (2026-12-18).

remont, app-store, cs2-coach, pacman-yay-gui, ksiegowosc, personal-finance,
messenger-check and foss-audit came with no family icon because nothing told
the session to draw one. The repo-contract gate now fails a Flutter app with no family foreground,
so each got a glyph here.
"""

from __future__ import annotations

# A paint roller -- remont, the flat renovation planner: the tool of the job.
#
# Geometry: filled roller cover x=224..736, y=200..360; the arm leaves its
# right end, drops at x=808 and returns along y=456 to the centre, then runs
# down into the filled handle x=464..560, y=560..824. Cover bottom (360) to
# the arm's top edge (420): 60px, clear of MIN_NEGATIVE_SPACE=36 after the fit.
_PAINT_ROLLER = """\
    <rect fill="{{ACCENT}}" stroke="none" x="224" y="200" width="512" height="160" rx="48"/>
    <path d="M 736 280 L 808 280 L 808 456 L 512 456 L 512 580"/>
    <rect fill="{{ACCENT}}" stroke="none" x="464" y="560" width="96" height="264" rx="40"/>"""

# A shopping bag holding a down arrow -- app-store, kuhy's own APK shelf:
# getting an app. The bag shape keeps it apart from dufs-cloud's cloud-down;
# it is taller than wide and flares out, so it does not read as a padlock.
#
# Geometry: bag top x=296..728 at y=336, flaring to x=248..776 at y=856,
# bottom corners r=48; a wide handle arc r=136 over x=376..648 standing on
# the top edge; arrow x=512 from y=520 to 680 with a chevron 80px wide each
# side. The bag is tall, so the fit shrinks it hard: the arrow keeps 104px
# (authoring) from each edge to stay over MIN_NEGATIVE_SPACE at final scale.
_BAG_DOWN = """\
    <path d="M 296 336 L 728 336 L 776 808 A 48 48 0 0 1 728 856 \
L 296 856 A 48 48 0 0 1 248 808 Z"/>
    <path d="M 376 336 L 376 304 A 136 136 0 0 1 648 304 L 648 336"/>
    <path d="M 512 520 L 512 680"/>
    <path d="M 432 600 L 512 680 L 592 600"/>"""

# A crosshair -- cs2-coach, the aim and utility trainer for Counter-Strike 2.
#
# Geometry: ring r=232 round the centre; four ticks cross it from r=344 in
# to r=136; a filled dot r=44 in the middle, 56px of ink gap from each tick
# end. Unlike the clock it has no hands and its ticks pierce the ring.
_CROSSHAIR = """\
    <circle cx="512" cy="512" r="232"/>
    <path d="M 512 168 L 512 376"/>
    <path d="M 512 648 L 512 856"/>
    <path d="M 168 512 L 376 512"/>
    <path d="M 648 512 L 856 512"/>
    <circle fill="{{ACCENT}}" stroke="none" cx="512" cy="512" r="44"/>"""

# Pac-Man eating pellets -- pacman-yay-gui, the GUI for Arch's pacman (whose
# name is the game's). The storage box already stands for home_inventory.
#
# Geometry: a filled disc r=240 at (400,512) with a 70-degree mouth, jaw tips
# at (597,374) and (597,650); pellets r=44 at x=708 and x=848, 52px apart.
# The near pellet clears both jaws by over 100px.
_PELLET_EATER = """\
    <path fill="{{ACCENT}}" stroke="none" \
d="M 400 512 L 597 374 A 240 240 0 1 0 597 650 Z"/>
    <circle fill="{{ACCENT}}" stroke="none" cx="708" cy="512" r="44"/>
    <circle fill="{{ACCENT}}" stroke="none" cx="848" cy="512" r="44"/>"""

# A calculator -- ksiegowosc, the bookkeeping of kuhy's one-person firm.
#
# Geometry: body x=248..776, y=168..856, corner r=64; filled display
# x=344..680, y=280..392; a 3x3 grid of filled 64px keys centred on
# x=392/512/632 and y=488/600/712: 48-56px between keys, 64px+ from the
# display and 76px from the walls (the fit thickens the wall stroke).
_CALCULATOR = """\
    <path d="M 312 168 L 712 168 A 64 64 0 0 1 776 232 L 776 792 \
A 64 64 0 0 1 712 856 L 312 856 A 64 64 0 0 1 248 792 L 248 232 \
A 64 64 0 0 1 312 168 Z"/>
    <rect fill="{{ACCENT}}" stroke="none" x="344" y="280" width="336" height="112" rx="16"/>
    <g fill="{{ACCENT}}" stroke="none">
        <rect x="360" y="456" width="64" height="64" rx="12"/>
        <rect x="480" y="456" width="64" height="64" rx="12"/>
        <rect x="600" y="456" width="64" height="64" rx="12"/>
        <rect x="360" y="568" width="64" height="64" rx="12"/>
        <rect x="480" y="568" width="64" height="64" rx="12"/>
        <rect x="600" y="568" width="64" height="64" rx="12"/>
        <rect x="360" y="680" width="64" height="64" rx="12"/>
        <rect x="480" y="680" width="64" height="64" rx="12"/>
        <rect x="600" y="680" width="64" height="64" rx="12"/>
    </g>"""

# Three falling candlesticks -- margin-call, the market-crash trading game:
# a price chart heading down into the margin call.
#
# Geometry: filled bodies 168 wide (2.3x the 72px wick, so they read as
# candles, not rollers) centred on x=272/512/752 with 72px between them
# (about 60px after the fit: clear of MIN_NEGATIVE_SPACE=36); each body
# hangs on a stroked wick through its centre. Each candle opens lower than
# the last, so the row reads as a falling chart, not track-bars' rise.
_CANDLES_DOWN = """\
    <path d="M 272 220 L 272 580"/>
    <rect fill="{{ACCENT}}" stroke="none" x="188" y="290" width="168" height="220" rx="20"/>
    <path d="M 512 350 L 512 710"/>
    <rect fill="{{ACCENT}}" stroke="none" x="428" y="420" width="168" height="220" rx="20"/>
    <path d="M 752 480 L 752 820"/>
    <rect fill="{{ACCENT}}" stroke="none" x="668" y="550" width="168" height="200" rx="20"/>"""


# A wallet with a card tucked in -- personal-finance, the spending and bills
# tracker: where the money sits before it goes anywhere.
#
# Geometry: stroked body x=200..824, y=340..800 (rx 72); a card stands out of
# its top edge, its top line at y=190 (78px of clear field down to the body's
# top edge, about 60px after the fit: clear of MIN_NEGATIVE_SPACE=36); the
# filled clasp x=600..860, y=500..640 joins the right wall, 124px clear of
# the top and bottom walls.
_WALLET = """\
    <path d="M 296 340 L 320 190 L 704 190 L 728 340"/>
    <path d="M 272 340 L 752 340 A 72 72 0 0 1 824 412 L 824 728 \
A 72 72 0 0 1 752 800 L 272 800 A 72 72 0 0 1 200 728 L 200 412 \
A 72 72 0 0 1 272 340 Z"/>
    <rect fill="{{ACCENT}}" stroke="none" x="600" y="500" width="260" height="140" rx="28"/>"""


# A speech bubble holding a tick -- messenger-check, which checks whether the
# phone can reach Messenger's servers: the chat, checked.
#
# Geometry: stroked bubble x=208..816, y=232..680 (corner r=96) with a tail
# that leaves the bottom wall at x=496, runs to its tip (352,808) and back up
# at x=352; the tick (384,456)->(468,540)->(640,372) sits 140px
# (centrelines) from the top and bottom walls. After the fit shrinks the
# drawing that leaves 41px of clear field between tick and bubble: clear of
# MIN_NEGATIVE_SPACE=36.
_BUBBLE_TICK = """\
    <path d="M 304 232 L 720 232 A 96 96 0 0 1 816 328 L 816 584 \
A 96 96 0 0 1 720 680 L 496 680 L 352 808 L 352 680 L 304 680 \
A 96 96 0 0 1 208 584 L 208 328 A 96 96 0 0 1 304 232 Z"/>
    <path d="M 384 456 L 468 540 L 640 372"/>"""


# A closed envelope -- mail-client, which reads and sends mail.
#
# Geometry: stroked body x=152..872, y=272..752 (rx 72); the flap runs from
# just inside the top corners down to (512,560), 192px above the bottom wall
# and 288px below the top one, so nothing closes up after the fit.
_ENVELOPE = """\
    <path d="M 224 272 L 800 272 A 72 72 0 0 1 872 344 L 872 680 \
A 72 72 0 0 1 800 752 L 224 752 A 72 72 0 0 1 152 680 L 152 344 \
A 72 72 0 0 1 224 272 Z"/>
    <path d="M 176 300 L 512 560 L 848 300"/>"""


# A magnifier with a keyhole in its lens -- foss-audit, which looks at each
# app on the phone and says whether it is open or locked.
#
# Geometry: stroked lens centre (440,440) r=200, handle on the 45-degree line
# from the rim to (670,670); filled keyhole: disc r=60 at (440,406) over a
# stem that widens to 88 at y=540. The drawing fits at a scale near 1, which
# leaves 56px between keyhole and rim: clear of MIN_NEGATIVE_SPACE=36.
_LENS_KEYHOLE = """\
    <circle cx="440" cy="440" r="200"/>
    <path d="M 581.4 581.4 L 670 670"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 440 346 A 60 60 0 0 1 468 459 L 484 540 L 396 540 L 412 459 \
A 60 60 0 0 1 440 346 Z"/>"""


# A calendar leaf with one marked day -- google-calendar-client, which shows
# and edits every event of the calendars.
#
# Geometry: stroked sheet x=192..832, y=256..840 (rx 72), the line under the
# month at y=440, two binder rings at x=352 and x=672 from y=168 to y=256;
# the marked day is a filled 152px square at (564..716, 564..716), off centre
# so that the leaf does not read as a window or a chest.
_CALENDAR_DAY = """\
    <path d="M 264 256 L 760 256 A 72 72 0 0 1 832 328 L 832 768 \
A 72 72 0 0 1 760 840 L 264 840 A 72 72 0 0 1 192 768 L 192 328 \
A 72 72 0 0 1 264 256 Z"/>
    <path d="M 192 440 L 832 440 M 352 168 L 352 256 M 672 168 L 672 256"/>
    <rect fill="{{ACCENT}}" stroke="none" x="564" y="564" width="152" \
height="152" rx="28"/>"""


# A screen with a pulse line in it -- pc-status, which shows how the PC is
# doing.
#
# Geometry: stroked body x=208..816, y=232..672 (rx 72), stand bar at y=812;
# the pulse runs x=352..672 and swings 80px to each side of y=452. The fit
# shrinks the drawing to 0.82 but not the stroke, so 140px between two centre
# lines is what leaves a gap above MIN_NEGATIVE_SPACE.
_SCREEN_PULSE = """\
    <path d="M 280 232 L 744 232 A 72 72 0 0 1 816 304 L 816 600 \
A 72 72 0 0 1 744 672 L 280 672 A 72 72 0 0 1 208 600 L 208 304 \
A 72 72 0 0 1 280 232 Z"/>
    <path d="M 352 452 L 424 452 L 488 372 L 552 532 L 608 452 L 672 452"/>
    <path d="M 392 812 L 632 812"/>"""


# A map pin with a bus front cut out of it -- osm-transit-planner, which plans
# trips by public transport on an OpenStreetMap map: the place, and the bus
# that goes there. Filled, because a bus drawn in strokes inside a stroked pin
# is a speck at 48dp.
#
# Geometry: filled pin, head r=296 about (512,436), tip rounded at y=908. The
# bus is an ``evenodd`` hole x=352..672, y=236..664 (body with two wheels);
# the windscreen and two r=36 headlights are filled again inside it. The fit
# shrinks it to 0.89: the narrowest gap, headlight to windscreen, wall or
# bottom edge (52px here), stays 46px, clear of MIN_NEGATIVE_SPACE=36.
_PIN_BUS = """\
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" d="\
M 512 908 A 36 36 0 0 1 485 896 C 384 776 216 624 216 436 \
A 296 296 0 0 1 808 436 C 808 624 640 776 539 896 A 36 36 0 0 1 512 908 Z \
M 424 236 A 72 72 0 0 0 352 308 L 352 572 A 40 40 0 0 0 376 609 L 376 628 \
A 36 36 0 0 0 448 628 L 448 612 L 576 612 L 576 628 A 36 36 0 0 0 648 628 \
L 648 609 A 40 40 0 0 0 672 572 L 672 308 A 72 72 0 0 0 600 236 Z \
M 408 300 L 616 300 L 616 436 L 408 436 Z \
M 408 524 A 36 36 0 1 0 480 524 A 36 36 0 1 0 408 524 Z \
M 544 524 A 36 36 0 1 0 616 524 A 36 36 0 1 0 544 524 Z"/>"""


# A round speech bubble with three dots -- foss-messenger-client, which reads
# and sends Messenger messages. Round, so that it does not read as one of the
# two square bubbles (prompt-bubble, bubble-tick).
#
# Geometry: stroked circle centre (512,480) r=320, its tail between 115 and
# 160 degrees with the tip at (216,800); three filled dots r=46 on y=480,
# 156px apart. The fit shrinks it to about 0.85, which leaves some 54px
# between two dots and between dot and wall: clear of MIN_NEGATIVE_SPACE=36.
_BUBBLE_DOTS = """\
    <path d="M 376.8 770 L 216 800 L 211.3 589.4 \
A 320 320 0 1 1 376.8 770 Z"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 310 480 A 46 46 0 1 0 402 480 A 46 46 0 1 0 310 480 Z \
M 466 480 A 46 46 0 1 0 558 480 A 46 46 0 1 0 466 480 Z \
M 622 480 A 46 46 0 1 0 714 480 A 46 46 0 1 0 622 480 Z"/>"""


# A tapered glass with a bent straw and a tick in it -- bolero-flavor-keeper,
# which sorts drink flavours into keepers and the rest.
#
# Geometry: walls from x=250/774 at the rim (y=360) to x=320/704 at the base
# (y=880); the tick's lowest point is (500,680).
_GLASS_TICK = """\
    <path d="M 250 360 L 774 360 L 704 880 L 320 880 Z"/>
    <path d="M 600 360 L 650 190 L 760 190"/>
    <path d="M 440 620 L 500 680 L 600 560"/>"""
