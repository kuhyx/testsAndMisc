"""Glyphs of the apps kept in kuhyx/archive (testsAndMisc-archive/).

The launcher gate covers them too, but nobody works on them any more, so they
have no entry in the registry.
"""

from __future__ import annotations

# A smiling theatre mask -- horatio, which helps an actor learn a script.
#
# Geometry: filled shield-shaped face x=212..812, y=216..856; two raised
# half-moon eyes 160px wide and a grin are cut out as evenodd holes, each over
# 70px from the rim and from the next hole.
_THEATRE_MASK = """\
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" d="\
M 212 248 Q 512 184 812 248 L 812 488 Q 812 744 512 856 Q 212 744 212 488 Z \
M 296 448 A 80 80 0 0 1 456 448 Z \
M 568 448 A 80 80 0 0 1 728 448 Z \
M 328 552 Q 512 632 696 552 Q 664 728 512 728 Q 360 728 328 552 Z"/>"""

# A tomato with clock hands -- pomodoro_app: the kitchen timer the method is
# named after. The leaves on top keep it apart from the clock of wake_alarm.
#
# Geometry: filled body 640 x 520 round (512,600); the hands are one 64px wide
# L-shaped hole; the leaves sit over the body, 47px clear of it after the fit.
_TOMATO_TIMER = """\
    <path fill="{{ACCENT}}" stroke="none" fill-rule="evenodd" d="\
M 512 372 C 640 312 832 380 832 592 C 832 768 696 860 512 860 \
C 328 860 192 768 192 592 C 192 380 384 312 512 372 Z \
M 480 464 L 544 464 L 544 600 L 664 600 L 664 664 L 480 664 Z"/>
    <path fill="{{ACCENT}}" stroke="none" d="\
M 512 316 Q 408 268 328 292 Q 376 204 468 220 L 488 136 L 552 136 \
L 556 220 Q 648 204 696 292 Q 616 268 512 316 Z"/>"""
