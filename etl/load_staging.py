"""Load the raw files into the Oracle staging tables (Phase 3, Task 3.3).

For each source this script:
  1. opens a run with ETL_CONTROL_PKG.start_run  (status RUNNING)
  2. checks every file against its SHA-256 in data/raw/manifest.csv
     (a file that changed since download is refused - the run FAILS)
  3. splits each line into columns and inserts it into the staging table
     with its run id, file name, line number and the ORIGINAL line text
  4. registers the file (name, SHA-256, bytes, rows) and COMMITS per file
  5. on any error: ETL_CONTROL_PKG.fail_run with the message, then stops

Nothing is cleaned or dropped here. Lines that cannot be split into
columns are still staged, with parse_error set (EMPTY_ROW, MALFORMED_LINE,
VALUE_TOO_LONG), so the PL/SQL validation step can reject them WITH a
reason. The run stays RUNNING until that step (Task 3.4) finishes it.

Scope (decision A, 2026-11-30):
  football-data.co.uk : every file (22 main divisions + 16 extra leagues)
  Transfermarkt       : Premier League (competition GB1) games, appearances,
                        lineups, events; the players who appear in them;
                        all clubs (needed for team-name mapping)

Connects as TACTICAL_APP (profile "app"): INSERT on staging + EXECUTE on
ETL_CONTROL_PKG is all it can do.

Usage (project root, venv active):
    python -m etl.load_staging --dry-run          # parse only, no database
    python -m etl.load_staging --source football
    python -m etl.load_staging --source transfermarkt
    python -m etl.load_staging --source fixtures      # newest fixtures folder (Phase 9)
    python -m etl.load_staging --source football --since auto
        # incremental (Phase 9): only rows dated on/after the latest played
        # match already in the database (or --since YYYY-MM-DD); main-league
        # files of older seasons are skipped
"""

from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import io
import logging
import sys
import time
from collections import Counter
from datetime import date, datetime
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterator

PROJECT_ROOT = Path(__file__).resolve().parent.parent
RAW = PROJECT_ROOT / "data" / "raw"
MANIFEST = RAW / "manifest.csv"
PKG = "tactical_admin.etl_control_pkg"
TRIGGERED_BY = "etl.load_staging"
BATCH_SIZE = 5_000
SCOPE_COMPETITION = "GB1"            # Transfermarkt code of the Premier League
EMPTY_LINE_MARKER = "<empty line>"   # stored as raw_record for a blank source line

log = logging.getLogger("load_staging")


# ---------------------------------------------------------------------------
# Staging table definitions: source column -> (staging column, max length)
# Lengths mirror sql/phase3/01_create_staging_tables.sql
# ---------------------------------------------------------------------------
@dataclass(frozen=True)
class Target:
    table: str
    columns: dict[str, tuple[str, int]]          # source name -> (column, size)
    aliases: dict[str, str] = field(default_factory=dict)   # alternative source names

    @property
    def staging_columns(self) -> list[str]:
        return [col for col, _ in self.columns.values()]


N, T, NAME = 30, 30, 100      # sizes match the staging DDL (01 + 01b)

FD_MAIN = Target("stg_fd_matches", {
    "Div": ("div", N), "Date": ("match_date", T), "Time": ("kickoff_time", N),
    "HomeTeam": ("home_team", NAME), "AwayTeam": ("away_team", NAME),
    "FTHG": ("fthg", N), "FTAG": ("ftag", N), "FTR": ("ftr", N),
    "HTHG": ("hthg", N), "HTAG": ("htag", N), "HTR": ("htr", N),
    "Referee": ("referee", NAME), "Attendance": ("attendance", T),
    "HS": ("hs", N), "AS": ("as_", N), "HST": ("hst", N), "AST": ("ast", N),
    "HF": ("hf", N), "AF": ("af", N), "HC": ("hc", N), "AC": ("ac", N),
    "HY": ("hy", N), "AY": ("ay", N), "HR": ("hr", N), "AR": ("ar", N),
    "HxG": ("hxg", N), "AxG": ("axg", N),
    "B365H": ("b365h", N), "B365D": ("b365d", N), "B365A": ("b365a", N),
    "AvgH": ("avgh", N), "AvgD": ("avgd", N), "AvgA": ("avga", N),
    "BbAvH": ("bbavh", N), "BbAvD": ("bbavd", N), "BbAvA": ("bbava", N),
}, aliases={"HT": "HomeTeam", "AT": "AwayTeam"})   # early Greek files

FD_EXTRA = Target("stg_fd_extra_matches", {
    "Country": ("country", 60), "League": ("league", NAME), "Season": ("season", T),
    "Date": ("match_date", T), "Time": ("kickoff_time", N),
    "Home": ("home_team", NAME), "Away": ("away_team", NAME),
    "HG": ("hg", N), "AG": ("ag", N), "Res": ("res", N),
    "AvgCH": ("avgch", N), "AvgCD": ("avgcd", N), "AvgCA": ("avgca", N),
    "B365CH": ("b365ch", N), "B365CD": ("b365cd", N), "B365CA": ("b365ca", N),
})

# Upcoming fixtures (Phase 9): both layouts go to one staging table
FD_FIX_MAIN = Target("stg_fd_fixtures", {
    "Div": ("div", N), "Date": ("match_date", T), "Time": ("kickoff_time", N),
    "HomeTeam": ("home_team", NAME), "AwayTeam": ("away_team", NAME), "Referee": ("referee", NAME),
    "B365H": ("b365h", N), "B365D": ("b365d", N), "B365A": ("b365a", N),
    "AvgH": ("avgh", N), "AvgD": ("avgd", N), "AvgA": ("avga", N),
})
FD_FIX_EXTRA = Target("stg_fd_fixtures", {
    "Country": ("country", 60), "League": ("league", NAME),
    "Date": ("match_date", T), "Time": ("kickoff_time", N),
    "Home": ("home_team", NAME), "Away": ("away_team", NAME),
    "B365H": ("b365h", N), "B365D": ("b365d", N), "B365A": ("b365a", N),
    "AvgH": ("avgh", N), "AvgD": ("avgd", N), "AvgA": ("avga", N),
})

TM_CLUBS = Target("stg_tm_clubs", {
    "club_id": ("club_id", T), "name": ("club_name", 200),
    "domestic_competition_id": ("domestic_competition_id", T),
})
TM_GAMES = Target("stg_tm_games", {
    "game_id": ("game_id", T), "competition_id": ("competition_id", T), "season": ("season", N),
    "round": ("round", 50), "date": ("game_date", T),
    "home_club_id": ("home_club_id", T), "away_club_id": ("away_club_id", T),
    "home_club_goals": ("home_club_goals", N), "away_club_goals": ("away_club_goals", N),
    "home_club_name": ("home_club_name", 200), "away_club_name": ("away_club_name", 200),
    "referee": ("referee", NAME), "attendance": ("attendance", T),
    "home_club_formation": ("home_club_formation", 40), "away_club_formation": ("away_club_formation", 40),
})
TM_PLAYERS = Target("stg_tm_players", {
    "player_id": ("player_id", T), "name": ("player_name", 200),
    "date_of_birth": ("date_of_birth", 30), "position": ("position", 30),
    "sub_position": ("sub_position", 40), "foot": ("foot", N),
    "height_in_cm": ("height_in_cm", N), "country_of_citizenship": ("country_of_citizenship", NAME),
    "current_club_id": ("current_club_id", T),
})
TM_APPEARANCES = Target("stg_tm_appearances", {
    "appearance_id": ("appearance_id", 40), "game_id": ("game_id", T), "player_id": ("player_id", T),
    "player_club_id": ("player_club_id", T), "date": ("game_date", T),
    "competition_id": ("competition_id", T), "yellow_cards": ("yellow_cards", N),
    "red_cards": ("red_cards", N), "goals": ("goals", N), "assists": ("assists", N),
    "minutes_played": ("minutes_played", N),
})
TM_LINEUPS = Target("stg_tm_lineups", {
    "game_id": ("game_id", T), "player_id": ("player_id", T), "club_id": ("club_id", T),
    "type": ("lineup_type", 30), "position": ("position", 40), "number": ("shirt_number", N),
    "team_captain": ("team_captain", N),
})
TM_EVENTS = Target("stg_tm_events", {
    "game_event_id": ("game_event_id", 60), "game_id": ("game_id", T), "minute": ("event_minute", N),
    "type": ("event_type", 30), "club_id": ("club_id", T), "player_id": ("player_id", T),
    "description": ("description", 400), "player_in_id": ("player_in_id", T),
    "player_assist_id": ("player_assist_id", T),
})


# ---------------------------------------------------------------------------
# Parsing
# ---------------------------------------------------------------------------
@dataclass
class StagedRow:
    line_no: int
    raw: str
    values: dict[str, str | None]       # staging column -> value
    parse_error: str | None = None


def decode(data: bytes) -> str:
    """UTF-8 when possible; the 15 older non-UTF-8 files are Windows/Latin-1."""
    try:
        return data.decode("utf-8-sig")
    except UnicodeDecodeError:
        return data.decode("latin-1")


def parse_lines(lines: Iterator[str], target: Target) -> Iterator[StagedRow]:
    """Split CSV lines into staging rows. Never drops a line silently."""
    header_line = next(lines, None)
    if header_line is None:
        return
    header = [h.strip() for h in next(csv.reader([header_line]))]
    while header and header[-1] == "":
        header.pop()
    width = len(header)
    # source column position -> (staging column, size); aliases resolve old names
    positions: dict[int, tuple[str, int]] = {}
    for i, name in enumerate(header):
        name = target.aliases.get(name, name)
        if name in target.columns and target.columns[name][0] not in {c for c, _ in positions.values()}:
            positions[i] = target.columns[name]

    for line_no, line in enumerate(lines, start=2):
        # Oracle stores '' as NULL and raw_record is NOT NULL, so a truly blank
        # line is recorded with a visible marker instead of an empty string
        raw = line.rstrip("\r\n") or EMPTY_LINE_MARKER
        fields = next(csv.reader([raw])) if raw != EMPTY_LINE_MARKER else []
        # EVERY staging column gets a value (None when the file has no such
        # column - e.g. seasons before 2019/20 have no kick-off Time)
        empty = {col: None for col in target.staging_columns}
        if not any(f.strip() for f in fields):
            yield StagedRow(line_no, raw, empty, "EMPTY_ROW")
            continue
        if len(fields) > width:
            if any(f.strip() for f in fields[width:]):
                yield StagedRow(line_no, raw, empty, "MALFORMED_LINE")
                continue
            fields = fields[:width]                       # extra EMPTY trailing commas
        fields += [""] * (width - len(fields))
        values = dict(empty)
        error = None
        for i, (col, size) in positions.items():
            value = fields[i].strip() or None
            if value is not None and len(value) > size:
                error = "VALUE_TOO_LONG"
            values[col] = value
        if error:
            yield StagedRow(line_no, raw, empty, error)
        else:
            yield StagedRow(line_no, raw, values)


def read_text_lines(path: Path) -> Iterator[str]:
    if path.suffix == ".gz":
        with gzip.open(path, "rt", encoding="utf-8", newline="") as fh:
            yield from fh
    else:
        yield from io.StringIO(decode(path.read_bytes()), newline="")


def file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_manifest() -> dict[str, str]:
    """relative file path -> SHA-256 recorded at download time."""
    with MANIFEST.open(encoding="utf-8", newline="") as fh:
        return {r["file"]: r["sha256"] for r in csv.DictReader(fh)
                if r["status"] in ("DOWNLOADED", "SKIPPED_EXISTS") and r["sha256"]}


# ---------------------------------------------------------------------------
# Work plan: which file goes to which staging table, with which filter
# ---------------------------------------------------------------------------
@dataclass
class FileJob:
    path: Path
    target: Target
    keep: object = None          # optional function(values) -> bool (scope filter)

    @property
    def rel(self) -> str:
        return self.path.relative_to(RAW).as_posix()


def match_day(text: str | None) -> date | None:
    """football-data dates: DD/MM/YYYY or DD/MM/YY. None if unreadable."""
    for fmt in ("%d/%m/%Y", "%d/%m/%y"):
        try:
            return datetime.strptime((text or "").strip(), fmt).date()
        except ValueError:
            pass
    return None


def football_jobs(since: date | None = None) -> list[FileJob]:
    """Every football-data file; with `since`, only rows dated on/after it
    (an unreadable date is kept, so validation rejects it with a reason) and
    no main-league files of seasons that ended before it."""
    fd = RAW / "football_data"
    keep = None
    if since is not None:
        keep = lambda v: (match_day(v.get("match_date")) or since) >= since
    jobs = [FileJob(p, FD_MAIN, keep) for p in sorted(fd.glob("[0-9][0-9][0-9][0-9]/*.csv"))
            if since is None or date(2001 + int(p.parent.name[:2]), 6, 30) >= since]
    jobs += [FileJob(p, FD_EXTRA, keep) for p in sorted((fd / "extra").glob("*.csv"))]
    return jobs


def latest_played_day() -> date:
    """The date of the most recent PLAYED match in the database."""
    from database.connection import get_connection
    with get_connection("app") as conn, conn.cursor() as cur:
        cur.execute("SELECT MAX(match_date) FROM tactical_admin.v_ml_matches WHERE match_status = 'PLAYED'")
        return cur.fetchone()[0].date()


def fixture_jobs(folder: str | None) -> list[FileJob]:
    """The two fixture files of one dated download (default: the newest)."""
    base = RAW / "football_data" / "fixtures"
    dated = sorted(p for p in base.glob("????-??-??") if p.is_dir()) if base.exists() else []
    if folder:
        dated = [p for p in dated if p.name == folder]
    if not dated:
        raise SystemExit(f"No fixtures folder {folder or ''} under {base} - run "
                         "python -m etl.download_sources --source fixtures first")
    return [FileJob(dated[-1] / "fixtures.csv", FD_FIX_MAIN),
            FileJob(dated[-1] / "new_league_fixtures.csv", FD_FIX_EXTRA)]


def transfermarkt_jobs(scope: dict[str, set[str]]) -> list[FileJob]:
    tm = RAW / "transfermarkt"
    in_comp = lambda v: v.get("competition_id") == SCOPE_COMPETITION
    in_games = lambda v: v.get("game_id") in scope["games"]
    in_players = lambda v: v.get("player_id") in scope["players"]
    return [
        FileJob(tm / "clubs.csv.gz", TM_CLUBS),                      # all clubs (mapping)
        FileJob(tm / "games.csv.gz", TM_GAMES, in_comp),
        FileJob(tm / "appearances.csv.gz", TM_APPEARANCES, in_comp),
        FileJob(tm / "game_lineups.csv.gz", TM_LINEUPS, in_games),
        FileJob(tm / "game_events.csv.gz", TM_EVENTS, in_games),
        FileJob(tm / "players.csv.gz", TM_PLAYERS, in_players),
    ]


def build_tm_scope() -> dict[str, set[str]]:
    """Premier League game ids, and every player who appears in those games."""
    scope = {"games": set(), "players": set()}
    for row in parse_lines(read_text_lines(RAW / "transfermarkt" / "games.csv.gz"), TM_GAMES):
        if row.values.get("competition_id") == SCOPE_COMPETITION:
            scope["games"].add(row.values["game_id"])
    for name, target in (("appearances", TM_APPEARANCES), ("game_lineups", TM_LINEUPS),
                         ("game_events", TM_EVENTS)):
        for row in parse_lines(read_text_lines(RAW / "transfermarkt" / f"{name}.csv.gz"), target):
            if row.values.get("game_id") in scope["games"]:
                for col in ("player_id", "player_in_id", "player_assist_id"):
                    if row.values.get(col):
                        scope["players"].add(row.values[col])
    return scope


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------
def insert_sql(target: Target) -> str:
    cols = ["run_id", "source_file", "source_line", "raw_record", "parse_error", *target.staging_columns]
    binds = ", ".join(f":{i + 1}" for i in range(len(cols)))
    return f"INSERT INTO tactical_admin.{target.table} ({', '.join(cols)}) VALUES ({binds})"


def stage_file(cur, run_id: int | None, job: FileJob) -> tuple[int, Counter]:
    """Parse one file and (unless dry run) insert it. Returns (rows staged, parse errors)."""
    sql = insert_sql(job.target)
    n_binds = sql.count(":")
    batch: list[list] = []
    staged = 0
    errors: Counter = Counter()
    for row in parse_lines(read_text_lines(job.path), job.target):
        if job.keep is not None and row.parse_error is None and not job.keep(row.values):
            continue                                  # outside the agreed scope
        staged += 1
        if row.parse_error:
            errors[row.parse_error] += 1
        # the bind row is built in a dry run too, so a dry run exercises exactly
        # the same code as a real load - only the executemany is skipped
        bind_row = [run_id, job.rel, row.line_no, row.raw[:4000], row.parse_error,
                    *(row.values[c] for c in job.target.staging_columns)]
        if len(bind_row) != n_binds:
            raise RuntimeError(f"{job.rel} line {row.line_no}: {len(bind_row)} values for {n_binds} columns")
        if not bind_row[3]:     # Oracle would store '' as NULL in the NOT NULL raw_record
            raise RuntimeError(f"{job.rel} line {row.line_no}: empty raw_record")
        batch.append(bind_row)
        if len(batch) >= BATCH_SIZE:
            if cur is not None:
                cur.executemany(sql, batch)
            batch.clear()
    if cur is not None and batch:
        cur.executemany(sql, batch)
    return staged, errors


def load_source(source: str, dry_run: bool, fixtures_folder: str | None = None,
                since: date | None = None) -> int:
    manifest = load_manifest()
    if source == "FOOTBALL_DATA":
        if since is not None:
            log.info("Incremental load: rows dated %s or later", since)
        jobs = football_jobs(since)
    elif source == "FD_FIXTURES":
        jobs = fixture_jobs(fixtures_folder)
    else:
        log.info("Building the Premier League scope (game and player ids) ...")
        scope = build_tm_scope()
        log.info("Scope: %d games, %d players", len(scope["games"]), len(scope["players"]))
        jobs = transfermarkt_jobs(scope)

    conn = cur = None
    run_id = None
    if not dry_run:
        from database.connection import get_connection     # only needed for real loads
        conn = get_connection("app")
        cur = conn.cursor()
        run_id = cur.callfunc(f"{PKG}.start_run", int, [source, TRIGGERED_BY])
        conn.commit()
        log.info("Started %s run %d", source, run_id)

    total = 0
    all_errors: Counter = Counter()
    started = time.perf_counter()
    try:
        for n, job in enumerate(jobs, 1):
            expected = manifest.get(job.rel)
            actual = file_sha256(job.path)
            if expected is None:
                raise RuntimeError(f"{job.rel} is not in the manifest - refusing an untracked file")
            if actual != expected:
                raise RuntimeError(f"{job.rel} changed since download (SHA-256 mismatch) - refusing it")
            staged, errors = stage_file(cur, run_id, job)
            if not dry_run:
                cur.callproc(f"{PKG}.register_file",
                             [run_id, job.rel, actual, job.path.stat().st_size, staged])
                conn.commit()                                # one commit per fully staged file
            total += staged
            all_errors.update(errors)
            log.info("[%d/%d] %-34s -> %-20s %8d rows%s", n, len(jobs), job.rel, job.target.table,
                     staged, f"  parse errors: {dict(errors)}" if errors else "")
    except Exception as exc:
        log.error("Run failed: %s", exc)
        if not dry_run:
            conn.rollback()                                   # drop the half-staged file
            cur.callproc(f"{PKG}.fail_run", [run_id, f"{type(exc).__name__}: {exc}"])
            conn.commit()
            log.error("Run %d marked FAILED", run_id)
            conn.close()
        return 1

    log.info("%s %s: %d files, %d rows staged, parse errors %s, %.0f s",
             "Dry run" if dry_run else f"Run {run_id}", source, len(jobs), total,
             dict(all_errors) or "none", time.perf_counter() - started)
    if not dry_run:
        status = cur.callfunc(f"{PKG}.run_status", str, [run_id])
        log.info("Run %d status: %s (finished by the validation step, Task 3.4)", run_id, status)
        conn.close()
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", choices=["football", "transfermarkt", "fixtures", "all"], default="all")
    parser.add_argument("--dry-run", action="store_true", help="parse and count only; no database")
    parser.add_argument("--fixtures-date", help="fixtures folder to load, YYYY-MM-DD (default: newest)")
    parser.add_argument("--since", help="football only: stage rows dated on/after YYYY-MM-DD, "
                                        "or 'auto' = the latest played match in the database")
    args = parser.parse_args(argv)

    (PROJECT_ROOT / "logs").mkdir(exist_ok=True)
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)-7s %(message)s",
        handlers=[logging.StreamHandler(sys.stdout),
                  logging.FileHandler(PROJECT_ROOT / "logs" / "load_staging.log", encoding="utf-8")])

    sources = {"football": ["FOOTBALL_DATA"], "transfermarkt": ["TRANSFERMARKT"], "fixtures": ["FD_FIXTURES"],
               "all": ["FOOTBALL_DATA", "TRANSFERMARKT"]}[args.source]
    since = None
    if args.since:
        since = latest_played_day() if args.since == "auto" else datetime.strptime(args.since, "%Y-%m-%d").date()
    return max(load_source(s, args.dry_run, args.fixtures_date, since) for s in sources)


if __name__ == "__main__":
    sys.exit(main())
