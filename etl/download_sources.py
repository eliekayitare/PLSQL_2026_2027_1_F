"""Download the raw data files used by the Tactical Intelligence System.

Sources (both public, no account needed):
  1. football-data.co.uk  - match results, team stats, referees, odds
       main leagues : https://www.football-data.co.uk/mmz4281/<season>/<division>.csv
       extra leagues: https://www.football-data.co.uk/new/<country>.csv
  2. Transfermarkt datasets (github.com/dcaribou/transfermarkt-datasets, CC0)
       players, appearances (minutes/cards per player), games, lineups, events...
  3. football-data.co.uk upcoming fixtures with pre-match odds (Phase 9)
       https://www.football-data.co.uk/fixtures.csv, .../new_league_fixtures.csv
       The files change every week, so each download goes to its own dated
       folder (football_data/fixtures/YYYY-MM-DD/) and earlier ones are kept.

Files are saved UNCHANGED in data/raw/ (the "raw zone"): cleaning happens later,
so we can always prove what the source looked like. Every attempt is recorded in
data/raw/manifest.csv (URL, status, size, SHA-256) and logs/download.log.

Usage (project root, venv active):
    python -m etl.download_sources                 # everything
    python -m etl.download_sources --source football --first 2526 --last 2526
    python -m etl.download_sources --force         # re-download existing files
    python -m etl.download_sources --source fixtures   # this week's fixtures (not part of "all")
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import logging
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent

FD_BASE = "https://www.football-data.co.uk"
# Main-league division codes on football-data.co.uk
FD_DIVISIONS = [
    "E0", "E1", "E2", "E3", "EC",      # England: Premier League .. National League
    "SC0", "SC1", "SC2", "SC3",        # Scotland
    "D1", "D2",                        # Germany
    "I1", "I2",                        # Italy
    "SP1", "SP2",                      # Spain
    "F1", "F2",                        # France
    "N1", "B1", "P1", "T1", "G1",      # Netherlands, Belgium, Portugal, Turkey, Greece
]
# Extra leagues: one file per country containing all seasons
FD_EXTRA = [
    "ARG", "AUT", "BRA", "CHN", "DNK", "FIN", "IRL", "JPN",
    "MEX", "NOR", "POL", "ROU", "RUS", "SWE", "SWZ", "USA",
]

FD_FIXTURE_FILES = ["fixtures.csv", "new_league_fixtures.csv"]

TM_BASE = "https://pub-e682421888d945d684bcae8890b0ec20.r2.dev/data"
TM_TABLES = [
    "competitions", "clubs", "players", "games", "club_games",
    "appearances", "game_lineups", "game_events",
]

USER_AGENT = "TacticalIntelligenceSystem-student-project/1.0"
PAUSE_SECONDS = 2            # be polite to the free football-data.co.uk server
RETRY_HTTP_CODES = {429, 500, 502, 503, 504}   # temporary server problems
RETRY_WAITS = (30, 90, 300)                    # seconds to wait before retries 2, 3 and 4
MANIFEST_FIELDS = ["downloaded_at_utc", "source", "url", "file", "status", "bytes", "sha256", "note"]

log = logging.getLogger("download")


def season_codes(first: str, last: str) -> list[str]:
    """'0001'..'2627' -> ['0001', '0102', ..., '2627']."""
    start, end = int(first[:2]), int(last[:2])
    return [f"{y % 100:02d}{(y + 1) % 100:02d}" for y in range(start, end + 1)]


def build_jobs(source: str, first: str, last: str, raw_dir: Path) -> list[tuple[str, str, Path]]:
    """Return (source, url, destination) for every file to fetch."""
    jobs = []
    if source in ("football", "all"):
        for season in season_codes(first, last):
            for div in FD_DIVISIONS:
                jobs.append(("football-data", f"{FD_BASE}/mmz4281/{season}/{div}.csv",
                             raw_dir / "football_data" / season / f"{div}.csv"))
        for country in FD_EXTRA:
            jobs.append(("football-data", f"{FD_BASE}/new/{country}.csv",
                         raw_dir / "football_data" / "extra" / f"{country}.csv"))
    if source == "fixtures":
        folder = raw_dir / "football_data" / "fixtures" / datetime.now().strftime("%Y-%m-%d")
        for name in FD_FIXTURE_FILES:
            jobs.append(("football-data", f"{FD_BASE}/{name}", folder / name))
    if source in ("transfermarkt", "all"):
        for table in TM_TABLES:
            jobs.append(("transfermarkt", f"{TM_BASE}/{table}.csv.gz",
                         raw_dir / "transfermarkt" / f"{table}.csv.gz"))
    return jobs


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _looks_like_html(path: Path) -> bool:
    """Error pages are HTML; real data files are CSV text or gzip bytes."""
    with path.open("rb") as fh:
        head = fh.read(512).lstrip(b"\xef\xbb\xbf \r\n\t").lower()
    return head.startswith((b"<!doctype", b"<html", b"<head"))


def _fetch_once(url: str, dest: Path) -> tuple[str, str]:
    """One download attempt. Never leaves half-written files behind."""
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    tmp = dest.with_suffix(dest.suffix + ".part")
    try:
        with urllib.request.urlopen(request, timeout=120) as resp, tmp.open("wb") as out:
            while chunk := resp.read(1 << 20):
                out.write(chunk)
    except urllib.error.HTTPError as exc:
        tmp.unlink(missing_ok=True)
        # football-data.co.uk answers 300 (or 404) when a division did not exist that season
        if exc.code in (300, 404):
            return "NOT_AVAILABLE", f"HTTP {exc.code}"
        return ("RETRY" if exc.code in RETRY_HTTP_CODES else "FAILED"), f"HTTP {exc.code}"
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        tmp.unlink(missing_ok=True)
        return "RETRY", str(exc)[:200]
    if tmp.stat().st_size == 0:
        tmp.unlink()
        return "RETRY", "empty file"
    if _looks_like_html(tmp):
        tmp.unlink()
        return "RETRY", "server returned an HTML page instead of data"
    tmp.replace(dest)
    return "DOWNLOADED", ""


def fetch(url: str, dest: Path) -> tuple[str, str]:
    """Download with retries and growing waits for temporary server problems."""
    note = ""
    for attempt, wait in enumerate((*RETRY_WAITS, None), 1):
        status, note = _fetch_once(url, dest)
        if status != "RETRY":
            return status, note
        if wait is None:
            break
        log.warning("  attempt %d failed (%s) - waiting %ds before retrying", attempt, note, wait)
        time.sleep(wait)
    return "FAILED", f"{note} (after {len(RETRY_WAITS) + 1} attempts)"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", choices=["football", "transfermarkt", "fixtures", "all"], default="all")
    parser.add_argument("--first", default="0001", help="first football-data season code (default 0001 = 2000/01)")
    parser.add_argument("--last", default="2627", help="last football-data season code (default 2627 = 2026/27)")
    parser.add_argument("--force", action="store_true", help="download again even if the file exists")
    parser.add_argument("--out", type=Path, default=PROJECT_ROOT / "data" / "raw", help="raw data folder")
    args = parser.parse_args(argv)

    raw_dir: Path = args.out
    raw_dir.mkdir(parents=True, exist_ok=True)
    (PROJECT_ROOT / "logs").mkdir(exist_ok=True)
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)-7s %(message)s",
        handlers=[logging.StreamHandler(sys.stdout),
                  logging.FileHandler(PROJECT_ROOT / "logs" / "download.log", encoding="utf-8")],
    )

    jobs = build_jobs(args.source, args.first, args.last, raw_dir)
    manifest_path = raw_dir / "manifest.csv"
    new_manifest = not manifest_path.exists()
    counts = {"DOWNLOADED": 0, "SKIPPED_EXISTS": 0, "NOT_AVAILABLE": 0, "FAILED": 0}
    log.info("Starting: %d files planned (source=%s, seasons %s-%s)", len(jobs), args.source, args.first, args.last)

    with manifest_path.open("a", newline="", encoding="utf-8") as mf:
        writer = csv.DictWriter(mf, fieldnames=MANIFEST_FIELDS)
        if new_manifest:
            writer.writeheader()
        for i, (source, url, dest) in enumerate(jobs, 1):
            dest.parent.mkdir(parents=True, exist_ok=True)
            if dest.exists() and not args.force:
                status, note = "SKIPPED_EXISTS", ""
            else:
                status, note = fetch(url, dest)
                if source == "football-data":
                    time.sleep(PAUSE_SECONDS)
            counts[status] += 1
            has_file = status in ("DOWNLOADED", "SKIPPED_EXISTS")
            writer.writerow({
                "downloaded_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S"),
                "source": source,
                "url": url,
                "file": dest.relative_to(raw_dir).as_posix(),
                "status": status,
                "bytes": dest.stat().st_size if has_file else "",
                "sha256": sha256_of(dest) if has_file else "",
                "note": note,
            })
            mf.flush()
            level = logging.WARNING if status == "FAILED" else logging.INFO
            log.log(level, "[%d/%d] %-14s %s %s", i, len(jobs), status, url, note)

    log.info("Finished: %s", ", ".join(f"{k}={v}" for k, v in counts.items()))
    log.info("Manifest: %s", manifest_path)
    return 1 if counts["FAILED"] else 0


if __name__ == "__main__":
    sys.exit(main())
