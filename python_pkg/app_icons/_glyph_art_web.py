"""Glyphs of the repos whose browser build is also their phone app (2026-12-24).

utils ``site_app/android.py`` packs those builds. Factory and gate are Godot games;
the board shows a page that the PC serves. The gallery is a page with an app of its own.
"""

from __future__ import annotations

# A framed picture -- artgate-gen, which checks game art before it goes in.
#
# Geometry: stroked frame x=176..848, y=232..792 (rx 72); filled sun r=56 at
# (344,400); filled peaks from y=420 down to y=672, 84px above the frame's ink.
_PICTURE_PEAKS = """\
    <rect x="176" y="232" width="672" height="560" rx="72"/>
    <circle fill="{{ACCENT}}" stroke="none" cx="352" cy="408" r="60"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 296 676 L 440 520 L 504 588 L 616 420 L 740 676 Z"/>"""

# A compass -- awesome-mcp-explorer: finding one's way among thousands of servers.
#
# Geometry: stroked ring r=320; a filled needle on the 45-degree line, tips
# 212px from the centre, waist 72px to each side.
_COMPASS = """\
    <circle cx="512" cy="512" r="320"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 662 362 L 574 574 L 362 662 L 450 450 Z"/>"""

# A magnifier over three bars -- cc-token-lens: what filled each request.
#
# Geometry: stroked lens centre (440,440) r=240; three filled bars 60 wide,
# 48px apart, on one base line at y=548.
_LENS_BARS = """\
    <circle cx="440" cy="440" r="240"/>
    <path d="M 609.7 609.7 L 750 750"/>
    <g fill="{{ACCENT}}" stroke="none">
        <rect x="302" y="440" width="60" height="108" rx="12"/>
        <rect x="410" y="324" width="60" height="224" rx="12"/>
        <rect x="518" y="392" width="60" height="156" rx="12"/>
    </g>"""

# A pencil over the line it writes -- draft-studio, the writing desk.
#
# Geometry: filled pencil at 45 degrees; a 48px cut parts the rubber end from
# the shaft; the stroked line runs along y=820 from x=520 to x=824.
_PENCIL_LINE = """\
    <g fill="{{ACCENT}}" stroke="none">
        <path d="M 200 824 L 240 630 L 588 282 L 742 436 L 394 784 Z"/>
        <path d="M 624 246 L 678 192 A 48 48 0 0 1 746 192 L 832 278 \
A 48 48 0 0 1 832 346 L 778 400 Z"/>
    </g>
    <path d="M 560 808 L 824 808"/>"""

# A cube seen from its corner -- gpu-mvs, which makes a solid out of photos.
#
# Geometry: stroked hexagon r=336 with the three edges that meet in front.
_CUBE = """\
    <path stroke-linejoin="round" d="\
M 512 176 L 803 344 L 803 680 L 512 848 L 221 680 L 221 344 Z"/>
    <path d="M 512 512 L 512 848 M 512 512 L 221 344 M 512 512 L 803 344"/>"""

# A manga page: four panels parted by slanted gutters -- mangatl.
#
# Geometry: filled panels on a page x=232..792, y=152..872; gutters 56px.
_MANGA_PANELS = """\
    <g fill="{{ACCENT}}" stroke="none">
        <path d="M 232 152 L 556 152 L 476 440 L 232 400 Z"/>
        <path d="M 616 152 L 792 152 L 792 492 L 534 450 Z"/>
        <path d="M 232 460 L 792 552 L 792 636 L 232 636 Z"/>
        <path d="M 232 696 L 440 696 L 488 872 L 232 872 Z"/>
        <path d="M 502 696 L 792 696 L 792 872 L 550 872 Z"/>
    </g>"""

# A spanner -- system-maintenance, the PC's upkeep plan.
#
# Geometry: filled; the open jaw is a 45-degree notch 148 wide in a disc r=190
# at (668,356); the handle, 132 wide, ends in a disc with an r=40 hole.
_SPANNER = """\
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" d="\
M 734 176 L 630 280 L 646 378 L 744 394 L 848 290 \
A 192 192 0 0 1 594 532 L 356 800 A 94 94 0 0 1 224 668 L 492 430 \
A 192 192 0 0 1 734 176 Z \
M 250 734 A 40 40 0 1 0 330 734 A 40 40 0 1 0 250 734 Z"/>"""

# A database drum -- sql-drills, SQL practice on a real PostgreSQL.
#
# Geometry: stroked drum x=232..792, lid ry=104 at y=288; two inner rings and
# the base follow the lid's front edge 164px apart.
_DATABASE = """\
    <ellipse cx="512" cy="288" rx="280" ry="104"/>
    <path d="M 232 288 L 232 736 A 280 104 0 0 0 792 736 L 792 288"/>
    <path d="M 232 512 A 280 104 0 0 0 792 512"/>"""

# A flash card with a bolt on a second card -- js-cards, runnable flash cards.
#
# Geometry: stroked card x=184..664, y=312..856 (rx 64); the card behind shows
# as an edge 164px up and to the right; filled bolt in the middle of the front.
_CARDS_BOLT = """\
    <rect x="184" y="312" width="480" height="544" rx="64"/>
    <path d="M 344 148 L 764 148 A 64 64 0 0 1 828 212 L 828 676"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 464 412 L 320 612 L 408 612 L 384 756 L 528 556 L 440 556 Z"/>"""

# A die showing five -- random-jpg: a picture by chance.
#
# Geometry: stroked square 624 wide (rx 112); filled pips r=52, 152px off centre.
_DIE_FIVE = """\
    <rect x="200" y="200" width="624" height="624" rx="112"/>
    <g fill="{{ACCENT}}" stroke="none">
        <circle cx="512" cy="512" r="56"/>
        <circle cx="360" cy="360" r="56"/>
        <circle cx="664" cy="360" r="56"/>
        <circle cx="360" cy="664" r="56"/>
        <circle cx="664" cy="664" r="56"/>
    </g>"""

# A factory -- parody-factory-builder, the conveyor-belt game.
#
# Geometry: filled saw-tooth roof with a chimney on the left; three windows
# 80px wide are cut out, 72px apart.
_FACTORY = """\
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" d="\
M 176 816 L 176 232 L 312 232 L 312 520 L 496 392 L 496 520 L 680 392 \
L 680 520 L 864 392 L 864 816 Z \
M 312 624 L 312 712 L 408 712 L 408 624 Z \
M 480 624 L 480 712 L 576 712 L 576 624 Z \
M 648 624 L 648 712 L 744 712 L 744 624 Z"/>"""

# A castle gate -- fifteen-dollar-siege: the thing to be stormed.
#
# Geometry: filled wall x=232..792 with three merlons 144 wide, 64px apart; the
# round-headed gate is a 192px hole down to the ground.
_CASTLE_GATE = """\
    <path fill="{{ACCENT}}" stroke="none" d="\
M 232 200 L 376 200 L 376 312 L 440 312 L 440 200 L 584 200 L 584 312 \
L 648 312 L 648 200 L 792 200 L 792 824 L 612 824 L 612 640 \
A 100 100 0 0 0 412 640 L 412 824 L 232 824 Z"/>"""

# A howitzer -- d30-artillery-sim.
#
# Geometry: the barrel is a 104px bar rising to the right, its muzzle brake a
# wider block at the end; the trail runs from its foot to the ground on the
# left. The stroked wheel r=112 hangs 54px clear of both.
_HOWITZER = """\
    <circle cx="492" cy="702" r="112"/>
    <path d="M 132 818 L 262 548"/>
    <path stroke-width="104" stroke-linecap="butt" d="M 240 540 L 760 280"/>
    <path stroke-width="168" stroke-linecap="butt" d="M 756 282 L 860 230"/>"""

# A board with three columns of work -- issue-dashboard, which hands GitHub
# issues to agents.
#
# Geometry: stroked frame x=192..832, y=192..832 (rx 72); three filled columns
# 104 wide hang from y=292, 64px apart and 64px off the frame's ink, each of
# another length.
_BOARD_COLUMNS = """\
    <rect x="192" y="192" width="640" height="640" rx="72"/>
    <g fill="{{ACCENT}}" stroke="none">
        <rect x="292" y="292" width="104" height="440" rx="20"/>
        <rect x="460" y="292" width="104" height="200" rx="20"/>
        <rect x="628" y="292" width="104" height="320" rx="20"/>
    </g>"""

# A screwdriver -- plainfix, whose repair guides start with "You turn the
# screw". A spanner is taken (system-maintenance).
#
# Geometry: drawn upright, then turned 45 degrees to the right. Handle 208
# wide with one 48px groove cut through it, a 64px shaft, a flat blade that
# narrows from 104 to 72.
_SCREWDRIVER = """\
    <g transform="rotate(45 512 512)" fill="{{ACCENT}}" stroke="none">
        <path d="M 408 204 A 104 104 0 0 1 616 204 L 616 392 L 408 392 Z"/>
        <path d="M 408 440 L 616 440 L 616 464 L 560 536 L 464 536 L 408 464 Z"/>
        <rect x="480" y="520" width="64" height="280"/>
        <path d="M 480 770 L 544 770 L 564 812 L 548 924 L 476 924 L 460 812 Z"/>
    </g>"""

# One tall and two square frames -- design-gallery, which shows the screens and
# components of every app side by side. The page's own icon has the same frames.
#
# Geometry: filled frames with rx 64, tall x=192..480, squares x=560..832, all
# between y=192 and y=832, 80px (across) and 96px (down) apart.
_GALLERY_FRAMES = """\
    <g fill="{{ACCENT}}" stroke="none">
        <rect x="192" y="192" width="288" height="640" rx="64"/>
        <rect x="560" y="192" width="272" height="272" rx="64"/>
        <rect x="560" y="560" width="272" height="272" rx="64"/>
    </g>"""

# A mortarboard with its tassel -- phd-roadmap-app, the way to a doctorate.
#
# Geometry: filled board, a rhombus 720 wide and 328 high round (512,396); the
# filled cap below follows its edge 56px lower; the tassel hangs at x=812.
_MORTARBOARD = """\
    <path fill="{{ACCENT}}" stroke="none" d="\
M 512 232 L 872 396 L 512 560 L 152 396 Z"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 300 520 L 512 616 L 724 520 L 724 668 C 724 744 612 792 512 792 \
C 412 792 300 744 300 668 Z"/>
    <path d="M 812 430 L 812 660"/>"""
