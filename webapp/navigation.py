"""Which pages each role sees (Phase 11).

Hiding a page is convenience, not security: every action a page offers is
checked again by Oracle (TIS_SECURITY_PKG.authorize), so a COACH who
reached an ADMIN page by any means would still be refused by the database.
"""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class PageSpec:
    path: str
    title: str
    icon: str
    help: str
    section: str
    roles: frozenset[str]


ALL = frozenset({"ADMIN", "COACH", "SCOUT"})

PAGES: list[PageSpec] = [
    PageSpec("app_pages/overview.py", "Overview", ":material/dashboard:",
             "Key numbers of the database, the active prediction model and the next predicted fixtures.",
             "", ALL),
    PageSpec("app_pages/league.py", "League & analytics", ":material/leaderboard:",
             "Any league table from 2000 to today, the title race, home advantage, club discipline "
             "and referee strictness - all computed from the results in Oracle.",
             "Football", ALL),
    PageSpec("app_pages/squad.py", "Squad", ":material/groups:",
             "Availability, injuries, fitness and scout reports of a club. What you may see and change "
             "is decided by Oracle from your role.",
             "Football", ALL),
    PageSpec("app_pages/lineups.py", "Lineups", ":material/sports:",
             "Build the starting XI for an upcoming match. Oracle blocks injured or suspended players "
             "and checks the lineup before it is confirmed.",
             "Football", frozenset({"COACH", "ADMIN"})),
    PageSpec("app_pages/predictions.py", "Predictions", ":material/query_stats:",
             "Our models against the bookmakers: upcoming fixtures, and the live track record once "
             "the results are in.",
             "Insights", ALL),
    PageSpec("app_pages/ask_ai.py", "Ask the AI", ":material/smart_toy:",
             "Ask football questions in plain English. A local, read-only AI answers from the statistics "
             "views and shows the SQL it ran.",
             "Insights", ALL),
    PageSpec("app_pages/admin.py", "Admin", ":material/admin_panel_settings:",
             "Change business rules live, manage accounts, read the audit log and check the data pipeline.",
             "Administration", frozenset({"ADMIN"})),
]


def pages_for_role(role: str) -> dict[str, list[PageSpec]]:
    """Sections -> pages this role may open, in menu order."""
    sections: dict[str, list[PageSpec]] = {}
    for p in PAGES:
        if role in p.roles:
            sections.setdefault(p.section, []).append(p)
    return sections
