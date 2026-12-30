"""Launcher names for every registered app, and the rules they must meet.

kuhy's rules (2026-10-23): a name starts with a capital, holds only ASCII
letters -- no spaces, underscores or punctuation -- and is short enough that
the Pixel launcher never truncates it with an ellipsis. ``signalbot_remote``
showed as ``signalbot_r...`` while the 12-character ``Daily limits`` fitted.
A character cap alone was not enough: the 10-letter ``FocusOwner`` was still
cut in the app drawer, so the rendered width in the launcher font is capped
too (:mod:`_label_widths`).

``repo_contract`` (kuhyx/utils) applies the same rules to every Flutter repo's
``android:label``, so an app that is not registered here is still held to them.
"""

from __future__ import annotations

import re
from typing import Final

from python_pkg.app_icons._label_widths import MAX_WIDTH, label_width

MAX_LENGTH: Final[int] = 10

_ASCII_LETTERS: Final[re.Pattern[str]] = re.compile(r"[A-Za-z]+")

LABELS: Final[dict[str, str]] = {
    "dufs_client": "Cloud",
    "focus_owner": "Focuser",
    "workout_app": "Workout",
    "wake_alarm_sync": "WakeAlarm",
    "diet_guard_app": "DietGuard",
    "todo": "Todo",
    "untools": "Untools",
    "punchme": "PunchMe",
    "restaurant_rater": "Rater",
    "habit_stack": "HabitStack",
    "home_inventory": "Inventory",
    "epopeja_karta": "Epopeja",
    "octoforge": "OctoForge",
    "kuhylog": "KuhyLog",
    "lyricanki": "LyricAnki",
    "betting_sim": "BettingSim",
    "home_guard_app": "Homer",
    "signalbot_remote": "SignalBot",
    "umbrella": "Umbrella",
    "book_guard_app": "BookGuard",
    "daily_limits": "DailyLimit",
    "tutor": "Tutor",
    "tunedeck": "TuneDeck",
    "sufler": "Sufler",
    # "Pielgrzymka" is one letter too long.
    "pielgrzymka": "Pielgrzym",
    "plainfix": "Plainfix",
    "macro_cam": "MacroCam",
    "kartka": "Kartka",
    "leetcode": "LeetGuard",
    "todoimpl": "TodoImpl",
    "logo_review": "LogoJudge",
    "mahjong": "Mahjong",
    # Provisional (kuhy decides later): "GameResearch" breaks the 10-char
    # rule and "GameStudy" the rendered-width rule.
    "game_research": "PlayStudy",
    "remont": "Remont",
    "app_store": "AppStore",
    "cs2_coach": "CSCoach",
    "pacman": "Pacman",
    # Provisional (kuhy had no pick, 2026-12-18): "Ksiegowosc" is too wide.
    "ksiegowosc": "Books",
    # Provisional (asked kuhy, 2026-12-19): "MarginCall" fits both rules.
    "margin_call": "MarginCall",
    # Provisional (asked kuhy, 2026-12-20): Polish like the app's tabs.
    "personal_finance": "Finanse",
    # Provisional (asked kuhy, 2026-12-22): "Messenger check" breaks both
    # the letters-only and the 10-char rule.
    "messenger_check": "MsgCheck",
    "mail_client": "Mail",
    "foss_audit": "FossAudit",
    "google_calendar_client": "Calendar",
    "pc_status": "PcStatus",
    # Provisional (kuhy decides later): "OSM Transit" has a space and "OsmTransit"
    # is 3 units too wide.
    "osm_transit_planner": "Transit",
    "foss_messenger_client": "Messenger",
    # Provisional (kuhy decides later).
    "bolero_flavor_keeper": "Bolero",
    # Provisional (2026-12-25): "Design gallery" is too long and has a space.
    "design_gallery": "Designs",
    # Provisional (2026-12-25): "PhD at WUT" has spaces.
    "phd_roadmap_app": "PhD",
    # Provisional (2026-12-25): "wsg-grabber" has a dash.
    "wsg_grabber": "Grabber",
    # Provisional (2026-12-27): "ClaudePhone" is too long, "ClaudeCode" too wide.
    "claude_phone": "Claude",
    # Provisional (2026-12-28): "UniversalTodo" is too long, and "Todo" is taken.
    "universal_todo": "Tasks",
    # kuhy, 2026-12-28. "Activity tracker" is too long and has a space.
    "activity_tracker": "Activity",
    # Provisional (2026-12-30, asked kuhy): "Watched in mpv" is too long and has
    # spaces, and "MpvWatched" is too wide.
    "watch_app": "Watched",
    # Provisional (2026-12-24, asked kuhy): the 13 phone versions made from a
    # browser build. Each full title is too long or has a space.
    "artgate_gen": "ArtGate",
    "awesome_mcp_explorer": "McpFinder",
    "cc_token_lens": "TokenLens",
    "draft_studio": "Drafts",
    "gpu_mvs": "GpuMvs",
    "mangatl": "MangaTl",
    "system_maintenance": "SysCare",
    "sql_drills": "SqlDrills",
    "js_cards": "JsCards",
    "random_jpg": "JpgMaker",
    "parody_factory_builder": "Factory",
    "fifteen_dollar_siege": "Siege",
    "d30_artillery_sim": "Artillery",
    # Provisional (2026-12-24): "Issue dashboard" is too long and has a space.
    "issue_dashboard": "Issues",
}


def label_problems(name: str) -> list[str]:
    """List every launcher-name rule a name breaks.

    Parameters:
    name (str): Candidate launcher label.

    Returns:
    list[str]: One message per broken rule; empty when the name is valid.
    """
    if not name:
        return ["label is empty"]
    problems: list[str] = []
    letters_only = _ASCII_LETTERS.fullmatch(name) is not None
    if not letters_only:
        problems.append(
            f"{name!r} must contain only ASCII letters (no spaces, _ or symbols)"
        )
    if not name[0].isupper():
        problems.append(f"{name!r} must start with a capital letter")
    # The width table only knows ASCII letters; other names already failed.
    if letters_only and label_width(name) > MAX_WIDTH:
        problems.append(
            f"{name!r} is {label_width(name)} wide in the launcher font; "
            f"at most {MAX_WIDTH} fit"
        )
    if len(name) > MAX_LENGTH:
        problems.append(
            f"{name!r} has {len(name)} characters; at most {MAX_LENGTH} fit"
        )
    return problems
