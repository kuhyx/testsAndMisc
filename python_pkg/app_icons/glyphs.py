"""Per-app glyph artwork for the shared icon family.

A glyph is a raw SVG fragment drawn in the 1024x1024 master canvas. It does not
need to be perfectly positioned: :mod:`python_pkg.app_icons.render` measures the
rendered ink and recentres the fragment, so every icon in the family sits at the
same optical height.

Fragments inherit ``fill="none"``, ``stroke``, ``stroke-width`` and round caps
from the wrapping group. A fragment that needs a filled silhouette instead
overrides those locally and uses :data:`~python_pkg.app_icons.style.ACCENT_MARKER`
for its colour.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Final

from python_pkg.app_icons._glyph_art import (
    _ANVIL,
    _BARBELL,
    _CHAIN_LINK,
    _CHECKLIST,
    _CLOCK,
    _CLOUD_DOWN,
    _DECISION_TREE,
    _QUILL_NIB,
    _RECEIPT_SPLIT,
    _SHIELD_CUTLERY,
    _STORAGE_BOX,
)
from python_pkg.app_icons._glyph_art_archive import _THEATRE_MASK, _TOMATO_TIMER
from python_pkg.app_icons._glyph_art_code import (
    _CODE_BRACKETS,
    _DOCUMENT_SPLIT,
    _PLAY_PROGRESS,
    _SCREEN_TICK_PLAY,
    _SQUARE_TICK,
    _TRAY_TICK,
)
from python_pkg.app_icons._glyph_art_extra import (
    _CAMERA,
    _FILM_DOWN,
    _GAMEPAD_REC,
    _HEADPHONES,
    _LIGHTBULB,
    _MAHJONG_TILE,
    _MITRE,
    _PHONE_PROMPT,
    _PROMPT_BUBBLE,
    _PULSE_LINE,
)
from python_pkg.app_icons._glyph_art_late import (
    _BAG_DOWN,
    _BUBBLE_DOTS,
    _BUBBLE_TICK,
    _CALCULATOR,
    _CALENDAR_DAY,
    _CANDLES_DOWN,
    _CROSSHAIR,
    _ENVELOPE,
    _GLASS_TICK,
    _LENS_KEYHOLE,
    _PAINT_ROLLER,
    _PELLET_EATER,
    _PIN_BUS,
    _SCREEN_PULSE,
    _WALLET,
)
from python_pkg.app_icons._glyph_art_more import (
    _BOWL_STAR,
    _HOURGLASS,
    _HOUSE_TICK,
    _NOTE_ASCENDER,
    _OPEN_BOOK,
    _PADLOCK_CLOSED,
    _PUNCH_CARD,
    _REMOTE_WAVE,
    _TRACK_BARS,
    _UMBRELLA,
)
from python_pkg.app_icons._glyph_art_web import (
    _BOARD_COLUMNS,
    _CARDS_BOLT,
    _CASTLE_GATE,
    _COMPASS,
    _CUBE,
    _DATABASE,
    _DIE_FIVE,
    _FACTORY,
    _GALLERY_FRAMES,
    _HOWITZER,
    _LENS_BARS,
    _MANGA_PANELS,
    _MORTARBOARD,
    _PENCIL_LINE,
    _PICTURE_PEAKS,
    _SCREWDRIVER,
    _SPANNER,
)


@dataclass(frozen=True)
class Glyph:
    """One app's artwork.

    Parameters:
    name (str): Stable identifier, used as the ``--glyph`` CLI value.
    description (str): What the glyph depicts, for ``--list`` output.
    body (str): SVG fragment drawn in the 1024x1024 master canvas.
    """

    name: str
    description: str
    body: str


GLYPHS: Final[dict[str, Glyph]] = {
    glyph.name: glyph
    for glyph in (
        Glyph("paint-roller", "Paint roller on a bent arm", _PAINT_ROLLER),
        Glyph("bag-down", "Shopping bag holding a down arrow", _BAG_DOWN),
        Glyph("crosshair", "Ring crossed by four ticks round a dot", _CROSSHAIR),
        Glyph("pellet-eater", "Open-mouthed disc before two pellets", _PELLET_EATER),
        Glyph("calculator", "Calculator with a display and nine keys", _CALCULATOR),
        Glyph("candles-down", "Three falling candlesticks", _CANDLES_DOWN),
        Glyph("wallet", "Wallet with a card tucked in and a clasp", _WALLET),
        Glyph("bubble-tick", "Speech bubble holding a tick", _BUBBLE_TICK),
        Glyph("bubble-dots", "Round speech bubble holding three dots", _BUBBLE_DOTS),
        Glyph("glass-tick", "Glass with a straw, holding a tick", _GLASS_TICK),
        Glyph("picture-peaks", "Framed picture of two peaks and a sun", _PICTURE_PEAKS),
        Glyph("compass", "Compass with a slanted needle", _COMPASS),
        Glyph("lens-bars", "Magnifier over three bars", _LENS_BARS),
        Glyph("pencil-line", "Pencil over the line it writes", _PENCIL_LINE),
        Glyph("cube", "Cube seen from its corner", _CUBE),
        Glyph("manga-panels", "Manga page of slanted panels", _MANGA_PANELS),
        Glyph("spanner", "Open spanner", _SPANNER),
        Glyph("screwdriver", "Flat screwdriver, blade down", _SCREWDRIVER),
        Glyph("database", "Database drum", _DATABASE),
        Glyph("cards-bolt", "Two flash cards, a bolt on the front one", _CARDS_BOLT),
        Glyph("die-five", "Die showing five", _DIE_FIVE),
        Glyph("factory", "Factory with a saw-tooth roof", _FACTORY),
        Glyph("castle-gate", "Castle wall with its gate open", _CASTLE_GATE),
        Glyph("howitzer", "Howitzer on its wheel", _HOWITZER),
        Glyph("mitre", "Mitre with a cross", _MITRE),
        Glyph("gallery-frames", "One tall and two square frames", _GALLERY_FRAMES),
        Glyph("mortarboard", "Mortarboard with its tassel", _MORTARBOARD),
        Glyph("board-columns", "Board with three columns of work", _BOARD_COLUMNS),
        Glyph("envelope", "Closed envelope with a pointed flap", _ENVELOPE),
        Glyph("lens-keyhole", "Magnifier with a keyhole in its lens", _LENS_KEYHOLE),
        Glyph("calendar-day", "Calendar leaf with one marked day", _CALENDAR_DAY),
        Glyph(
            "screen-pulse",
            "Screen with a pulse line on a stand bar",
            _SCREEN_PULSE,
        ),
        Glyph("pin-bus", "Map pin with a bus front cut out of it", _PIN_BUS),
        Glyph("cloud-down", "Cloud with a download arrow", _CLOUD_DOWN),
        Glyph("barbell", "Barbell with plates and collars", _BARBELL),
        Glyph("clock", "Clock face with hands", _CLOCK),
        Glyph("punch-card", "Time card with punched holes", _PUNCH_CARD),
        Glyph("shield-cutlery", "Shield guarding a fork and knife", _SHIELD_CUTLERY),
        Glyph("checklist", "Two ticked-off list rows", _CHECKLIST),
        Glyph("chain-link", "Two interlocking chain links", _CHAIN_LINK),
        Glyph("storage-box", "Isometric storage carton", _STORAGE_BOX),
        Glyph("receipt-split", "Torn receipt with a perforated split", _RECEIPT_SPLIT),
        Glyph("quill-nib", "Dip-pen nib with vent hole and slit", _QUILL_NIB),
        Glyph("anvil", "Blacksmith's anvil with horn and flared foot", _ANVIL),
        Glyph(
            "note-ascender",
            "Eighth note whose stem doubles as a letterform ascender on a baseline",
            _NOTE_ASCENDER,
        ),
        Glyph("track-bars", "Rising log bars with a plotted trend point", _TRACK_BARS),
        Glyph(
            "decision-tree",
            "Node branching into two levels of child nodes",
            _DECISION_TREE,
        ),
        Glyph(
            "padlock-closed",
            "Closed padlock with a punched-out keyhole",
            _PADLOCK_CLOSED,
        ),
        Glyph("bowl-star", "Filled star above an open bowl", _BOWL_STAR),
        Glyph("house-tick", "House outline with a tick inside", _HOUSE_TICK),
        Glyph("umbrella", "Filled umbrella canopy over a J-handle", _UMBRELLA),
        Glyph("open-book", "Open book, two filled pages", _OPEN_BOOK),
        Glyph("hourglass", "Capped hourglass with sand still in the top", _HOURGLASS),
        Glyph(
            "remote-wave",
            "Handset with punched buttons under a broadcast arc",
            _REMOTE_WAVE,
        ),
        Glyph("lightbulb", "Filled lightbulb over a two-bar screw base", _LIGHTBULB),
        Glyph("headphones", "Headband arc over two filled ear cups", _HEADPHONES),
        Glyph(
            "prompt-bubble",
            "Speech bubble with a tail and two text lines",
            _PROMPT_BUBBLE,
        ),
        Glyph("camera", "Camera body with a viewfinder hump and a lens", _CAMERA),
        Glyph(
            "document-split",
            "Page with a filled folded corner over a split lower panel",
            _DOCUMENT_SPLIT,
        ),
        Glyph("code-brackets", "Angle brackets around a slash: </>", _CODE_BRACKETS),
        Glyph(
            "screen-tick-play",
            "Rounded screen holding a tick and a filled play triangle",
            _SCREEN_TICK_PLAY,
        ),
        Glyph("square-tick", "Rounded square holding a tick", _SQUARE_TICK),
        Glyph("tray-tick", "Open tray with a tick dropping in", _TRAY_TICK),
        Glyph("play-progress", "Play triangle over a progress bar", _PLAY_PROGRESS),
        Glyph("theatre-mask", "Smiling theatre mask", _THEATRE_MASK),
        Glyph("tomato-timer", "Tomato with clock hands cut out", _TOMATO_TIMER),
        Glyph("film-down", "Film frame with a down arrow cut out", _FILM_DOWN),
        Glyph("phone-prompt", "Phone holding a shell prompt", _PHONE_PROMPT),
        Glyph("pulse-line", "Pulse line with a peak and a trough", _PULSE_LINE),
        Glyph("mahjong-tile", "Upright tile with one filled dot", _MAHJONG_TILE),
        Glyph(
            "gamepad-rec",
            "Filled gamepad with d-pad and button holes under a record dot",
            _GAMEPAD_REC,
        ),
    )
}


def get_glyph(name: str) -> Glyph:
    """Look up a glyph by name.

    Parameters:
    name (str): Glyph identifier, e.g. ``"barbell"``.

    Returns:
    Glyph: The matching glyph.

    Raises:
    KeyError: If no glyph with that name exists. The message lists the
        available names, since this is usually a CLI typo.
    """
    try:
        return GLYPHS[name]
    except KeyError:
        available = ", ".join(sorted(GLYPHS))
        msg = f"unknown glyph {name!r}; available: {available}"
        raise KeyError(msg) from None
