"""Profile the raw data BEFORE designing tables (Phase 2, Task 2.3).

Profiling = measuring what the data really contains: row counts, date ranges,
which columns exist, missing values, duplicates and values that break our
business rules. The database design is based on these facts, not on guesses.

Reads data/raw/ (never modifies it) and writes:
    docs/evidence/phase2/data_profile.md

Usage (project root, venv active):
    python -m etl.profile_sources
"""

from __future__ import annotations

import csv
import io
import sys
from collections import Counter
from datetime import datetime
from pathlib import Path

import pandas as pd

PROJECT_ROOT = Path(__file__).resolve().parent.parent
RAW = PROJECT_ROOT / "data" / "raw"
FD_DIR = RAW / "football_data"
TM_DIR = RAW / "transfermarkt"
REPORT = PROJECT_ROOT / "docs" / "evidence" / "phase2" / "data_profile.md"

FD_KEY = ["Div", "Date", "HomeTeam", "AwayTeam"]
FD_NUMERIC = ["FTHG", "FTAG", "HS", "AS", "HST", "AST", "HF", "AF", "HC", "AC", "HY", "AY", "HR", "AR"]
FD_COVERAGE = ["Referee", "HS", "HST", "HF", "HC", "HY", "HR", "B365H", "HxG"]


class Report:
    def __init__(self) -> None:
        self.lines: list[str] = []

    def h(self, text: str, level: int = 2) -> None:
        self.lines += ["", "#" * level + " " + text, ""]

    def p(self, text: str = "") -> None:
        self.lines.append(text)

    def table(self, df: pd.DataFrame) -> None:
        df = df.fillna("")
        self.lines.append("| " + " | ".join(map(str, df.columns)) + " |")
        self.lines.append("|" + "---|" * len(df.columns))
        for row in df.itertuples(index=False):
            self.lines.append("| " + " | ".join(map(str, row)) + " |")
        self.lines.append("")


def pct(part: int, whole: int) -> str:
    return f"{100 * part / whole:.1f}%" if whole else "n/a"


# Some early files use short column names for the teams
FD_RENAME = {"HT": "HomeTeam", "AT": "AwayTeam"}


def read_fd_file(path: Path) -> tuple[pd.DataFrame, dict[str, int], bool]:
    """Read one football-data CSV robustly.

    Returns (rows, quirk_counts, was_utf8). Quirks found while profiling:
      - rows with extra EMPTY trailing fields (older files): real matches, the
        extra commas are trimmed;
      - rows with extra NON-empty fields: truly malformed, dropped and counted;
      - fully empty rows (spreadsheet leftovers): dropped and counted.
    """
    raw = path.read_bytes()
    try:
        text = raw.decode("utf-8-sig")
        utf8 = True
    except UnicodeDecodeError:
        text, utf8 = raw.decode("latin-1"), False
    records = list(csv.reader(io.StringIO(text)))
    header = [h.strip() for h in records[0]]
    while header and header[-1] == "":                 # trailing empty header cells
        header.pop()
    width = len(header)
    quirks = {"trailing_commas_trimmed": 0, "malformed_dropped": 0, "empty_rows_dropped": 0,
              "bad_header_names": 0}
    seen: Counter = Counter()
    for i, name in enumerate(header):              # blank or repeated column names
        if not name or seen[name]:
            quirks["bad_header_names"] += 1
            header[i] = f"{name or 'blank'}__dup{i}"
        seen[name] += 1
    rows = []
    for rec in records[1:]:
        if not any(cell.strip() for cell in rec):
            quirks["empty_rows_dropped"] += 1
            continue
        if len(rec) > width:
            if any(cell.strip() for cell in rec[width:]):
                quirks["malformed_dropped"] += 1
                continue
            quirks["trailing_commas_trimmed"] += 1
            rec = rec[:width]
        rows.append(rec + [""] * (width - len(rec)))
    df = pd.DataFrame(rows, columns=header).replace("", pd.NA)
    df = df.rename(columns={k: v for k, v in FD_RENAME.items() if v not in df.columns})
    return df, quirks, utf8


def profile_football_main(rep: Report) -> pd.DataFrame:
    rep.h("1. football-data.co.uk - main leagues (22 divisions, 2000/01 - 2026/27)")
    frames, quirks, non_utf8, files = [], Counter(), 0, 0
    for path in sorted(FD_DIR.glob("[0-9][0-9][0-9][0-9]/*.csv")):
        df, file_quirks, utf8 = read_fd_file(path)
        files += 1
        quirks.update(file_quirks)
        non_utf8 += not utf8
        df["season_code"] = path.parent.name
        frames.append(df)
    fd = pd.concat(frames, ignore_index=True, sort=False)
    total = len(fd)

    dates = pd.to_datetime(fd["Date"], dayfirst=True, errors="coerce", format="mixed")
    key_missing = fd[FD_KEY].isna().any(axis=1)
    dup = fd.duplicated(subset=FD_KEY, keep="first") & ~key_missing
    no_result = fd[["FTHG", "FTAG"]].isna().any(axis=1)

    rep.p(f"- Files read: **{files}**; rows: **{total:,}**")
    rep.p(f"- Files not in UTF-8 (need encoding handling): **{non_utf8}**")
    rep.p(f"- Real matches with extra empty trailing commas (kept, commas trimmed): "
          f"**{quirks['trailing_commas_trimmed']:,}**")
    rep.p(f"- Malformed lines (extra non-empty fields, dropped): **{quirks['malformed_dropped']}**")
    rep.p(f"- Empty spreadsheet rows (dropped): **{quirks['empty_rows_dropped']}**")
    rep.p(f"- Blank or repeated column names in headers (renamed `<name>__dup<n>`): "
          f"**{quirks['bad_header_names']}**")
    rep.p("- Early Greek files (2000/01-2004/05) name the team columns `HT`/`AT`: renamed to `HomeTeam`/`AwayTeam`")
    rep.p(f"- Date range: **{dates.min():%Y-%m-%d}** to **{dates.max():%Y-%m-%d}**; "
          f"unparseable dates: **{int(dates.isna().sum())}**")
    rep.p(f"- Rows missing a key field (division/date/teams): **{int(key_missing.sum())}**")
    rep.p(f"- Duplicate matches (same division, date, home, away): **{int(dup.sum())}**")
    rep.p(f"- Rows without a final score: **{int(no_result.sum())}**")

    neg = {}
    for col in FD_NUMERIC:
        if col in fd:
            values = pd.to_numeric(fd[col], errors="coerce")
            neg[col] = int((values < 0).sum())
    rep.p(f"- Negative goal/stat/card values: **{sum(neg.values())}** "
          f"({', '.join(f'{k}={v}' for k, v in neg.items() if v) or 'none'})")

    rep.h("Column coverage (share of rows where the value is present)", 3)
    cov = pd.DataFrame({
        "column": FD_COVERAGE,
        "rows_with_value": [int(fd[c].notna().sum()) if c in fd else 0 for c in FD_COVERAGE],
    })
    cov["share"] = [pct(n, total) for n in cov["rows_with_value"]]
    rep.table(cov)

    rep.h("Rows per division", 3)
    per_div = fd.groupby("Div", dropna=False).agg(
        matches=("Div", "size"),
        first_season=("season_code", "min"),
        last_season=("season_code", "max"),
        teams=("HomeTeam", "nunique"),
        with_referee=("Referee", "count") if "Referee" in fd else ("Div", "size"),
    ).reset_index()
    rep.table(per_div)
    return fd


def profile_football_extra(rep: Report) -> int:
    rep.h("2. football-data.co.uk - extra leagues (one file per country)")
    rows = []
    for path in sorted((FD_DIR / "extra").glob("*.csv")):
        df, quirks, utf8 = read_fd_file(path)
        dup = int(df.duplicated(subset=["Country", "League", "Date", "Home", "Away"]).sum())
        seasons = df["Season"].dropna().astype(str)
        rows.append({"file": path.name, "matches": len(df), "first_season": seasons.min(),
                     "last_season": seasons.max(), "duplicates": dup,
                     "malformed": quirks["malformed_dropped"], "utf8": "yes" if utf8 else "no"})
    t = pd.DataFrame(rows)
    rep.p(f"- Files: **{len(t)}**; rows: **{int(t['matches'].sum()):,}**")
    rep.p("- Columns: results and betting odds only. **No shots, fouls, cards or referees.**")
    rep.p()
    rep.table(t)
    return int(t["matches"].sum())


def read_tm(table: str, **kwargs) -> pd.DataFrame:
    return pd.read_csv(TM_DIR / f"{table}.csv.gz", **kwargs)


def profile_transfermarkt(rep: Report) -> None:
    rep.h("3. Transfermarkt datasets (player level, CC0)")
    sizes = []
    for table in ["competitions", "clubs", "players", "games", "club_games",
                  "appearances", "game_lineups", "game_events"]:
        n = sum(len(chunk) for chunk in read_tm(table, usecols=[0], chunksize=500_000))
        sizes.append({"table": table, "rows": f"{n:,}"})
    rep.table(pd.DataFrame(sizes))

    players = read_tm("players", usecols=["player_id", "date_of_birth", "position", "sub_position"])
    players["dob"] = pd.to_datetime(players["date_of_birth"], errors="coerce")
    games = read_tm("games", usecols=["game_id", "competition_id", "season", "date", "referee",
                                      "home_club_formation", "home_club_id", "away_club_id"])
    apps = read_tm("appearances", usecols=["appearance_id", "game_id", "player_id", "date",
                                           "competition_id", "yellow_cards", "red_cards",
                                           "goals", "assists", "minutes_played"])

    rep.h("Players", 3)
    rep.p(f"- Players: **{len(players):,}**; missing date of birth: **{int(players['dob'].isna().sum()):,}** "
          f"({pct(int(players['dob'].isna().sum()), len(players))})")
    rep.p(f"- Missing position: **{int(players['position'].isna().sum()):,}**; "
          f"duplicate player_id: **{int(players['player_id'].duplicated().sum())}**")
    rep.p("- Positions: " + ", ".join(f"{k} {v:,}" for k, v in players["position"].value_counts().items()))

    rep.h("Appearances (one row = one player in one match)", 3)
    apps["date"] = pd.to_datetime(apps["date"], errors="coerce")
    a = apps.merge(players[["player_id", "dob"]], on="player_id", how="left")
    age = (a["date"] - a["dob"]).dt.days / 365.25
    out_of_range = ((age < 15) | (age > 45)) & age.notna()
    rep.p(f"- Date range: **{apps['date'].min():%Y-%m-%d}** to **{apps['date'].max():%Y-%m-%d}**")
    rep.p(f"- Duplicate appearance_id: **{int(apps['appearance_id'].duplicated().sum())}**; "
          f"same player twice in one game: **{int(apps.duplicated(['game_id', 'player_id']).sum())}**")
    rep.p(f"- Appearances whose player is unknown in players: **{int(a['dob'].isna().sum() - a['player_id'].isin(players.loc[players['dob'].isna(), 'player_id']).sum()):,}**")
    rep.p(f"- Age at match outside 15-45 (business rule 3): **{int(out_of_range.sum()):,}**")
    for col in ["yellow_cards", "red_cards", "goals", "assists", "minutes_played"]:
        v = apps[col]
        rep.p(f"- `{col}`: min {v.min()}, max {v.max()}, missing {int(v.isna().sum())}, negative {int((v < 0).sum())}")
    rep.p(f"- minutes_played above 120 (impossible in one match): **{int((apps['minutes_played'] > 120).sum())}**")

    rep.h("Premier League (GB1) coverage - basis for the squad features", 3)
    pl = games[games["competition_id"] == "GB1"]
    pl_apps = apps[apps["competition_id"] == "GB1"]
    per_season = pl.groupby("season").agg(games=("game_id", "size"),
                                           with_referee=("referee", "count"),
                                           with_formation=("home_club_formation", "count")).reset_index()
    per_season = per_season.merge(
        pl_apps.merge(games[["game_id", "season"]], on="game_id").groupby("season")
        .agg(appearances=("appearance_id", "size"), players=("player_id", "nunique")).reset_index(),
        on="season", how="left")
    rep.table(per_season)


def team_name_preview(rep: Report, fd: pd.DataFrame) -> None:
    rep.h("4. Team names differ between sources (needs a mapping table)")
    clubs = read_tm("clubs", usecols=["club_id", "name", "domestic_competition_id"])
    fd_names = sorted(fd.loc[(fd["Div"] == "E0") & (fd["season_code"] == "2526"), "HomeTeam"].dropna().unique())
    tm_names = sorted(clubs.loc[clubs["domestic_competition_id"] == "GB1", "name"].unique())
    rep.p("Premier League 2025/26 names in football-data.co.uk vs clubs Transfermarkt lists "
          "under GB1 (first 10 each):")
    rep.p()
    n = min(10, max(len(fd_names), len(tm_names)))
    rep.table(pd.DataFrame({"football-data.co.uk": (fd_names + [""] * n)[:n],
                            "Transfermarkt": (tm_names + [""] * n)[:n]}))
    exact = len(set(fd_names) & set(tm_names))
    rep.p(f"- Exact matches: **{exact} of {len(fd_names)}**: the rest need an explicit mapping.")


def main() -> int:
    if not FD_DIR.exists() or not TM_DIR.exists():
        print("data/raw is missing - run: python -m etl.download_sources", file=sys.stderr)
        return 1
    rep = Report()
    rep.p("# Raw data profile")
    rep.p()
    rep.p(f"Generated {datetime.now():%Y-%m-%d %H:%M} by `python -m etl.profile_sources` "
          "from the files listed in `data/raw/manifest.csv`. Raw files are not modified.")
    print("Profiling football-data.co.uk main leagues ...")
    fd = profile_football_main(rep)
    print("Profiling football-data.co.uk extra leagues ...")
    extra = profile_football_extra(rep)
    rep.h("Total match records from football-data.co.uk")
    rep.p(f"**{len(fd):,} + {extra:,} = {len(fd) + extra:,}** raw rows (before removing duplicates/invalid rows).")
    print("Profiling Transfermarkt (large files, ~1 minute) ...")
    profile_transfermarkt(rep)
    team_name_preview(rep, fd)

    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text("\n".join(rep.lines) + "\n", encoding="utf-8")
    print(f"Report written: {REPORT.relative_to(PROJECT_ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
