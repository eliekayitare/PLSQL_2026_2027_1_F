"""
filter_transfermarkt.py  -  Day 1
Cuts the big Kaggle "player-scores" CSVs down to UEFA Champions League
(competition_id = 'CL'), seasons 2022-2025, and writes small CSVs that
match the Oracle staging tables (02_staging.sql) column for column.

Also writes 3 templates you fill by hand on Day 3:
  referee_country_template.csv   - nationality of every referee
  club_country_template.csv      - country of clubs missing from clubs.csv
  stadium_capacity_template.csv  - capacity of every stadium used

Usage:
  python filter_transfermarkt.py  <folder with kaggle csvs>  <output folder>
"""

import csv
import os
import sys
from collections import Counter

COMPETITION = "CL"
SEASONS = {"2022", "2023", "2024", "2025"}

# output file -> (input file, list of (output column, input column))
COLUMNS = {
    "games": ("games.csv", [
        ("game_id", "game_id"), ("competition_id", "competition_id"), ("season", "season"),
        ("round", "round"), ("game_date", "date"),
        ("home_club_id", "home_club_id"), ("away_club_id", "away_club_id"),
        ("home_club_goals", "home_club_goals"), ("away_club_goals", "away_club_goals"),
        ("home_club_name", "home_club_name"), ("away_club_name", "away_club_name"),
        ("stadium", "stadium"), ("attendance", "attendance"), ("referee", "referee"),
        ("url", "url"),
    ]),
    "game_events": ("game_events.csv", [
        ("game_event_id", "game_event_id"), ("game_id", "game_id"), ("minute", "minute"),
        ("type", "type"), ("club_id", "club_id"), ("player_id", "player_id"),
        ("description", "description"), ("player_in_id", "player_in_id"),
        ("player_assist_id", "player_assist_id"),
    ]),
    "game_lineups": ("game_lineups.csv", [
        ("game_lineups_id", "game_lineups_id"), ("game_id", "game_id"), ("club_id", "club_id"),
        ("player_id", "player_id"), ("player_name", "player_name"), ("type", "type"),
        ("position", "position"), ("shirt_number", "number"), ("team_captain", "team_captain"),
    ]),
    "appearances": ("appearances.csv", [
        ("appearance_id", "appearance_id"), ("game_id", "game_id"), ("player_id", "player_id"),
        ("player_club_id", "player_club_id"), ("yellow_cards", "yellow_cards"),
        ("red_cards", "red_cards"), ("goals", "goals"), ("assists", "assists"),
        ("minutes_played", "minutes_played"),
    ]),
    "clubs": ("clubs.csv", [
        ("club_id", "club_id"), ("name", "name"),
        ("domestic_competition_id", "domestic_competition_id"),
        ("stadium_name", "stadium_name"), ("stadium_seats", "stadium_seats"),
    ]),
    "players": ("players.csv", [
        ("player_id", "player_id"), ("name", "name"), ("position", "position"),
        ("country_of_citizenship", "country_of_citizenship"), ("date_of_birth", "date_of_birth"),
    ]),
    "competitions": ("competitions.csv", [
        ("competition_id", "competition_id"), ("name", "name"), ("country_name", "country_name"),
    ]),
}


def read_rows(folder, file_name):
    """Yield each row of a CSV as a dict (streams, so big files are fine)."""
    path = os.path.join(folder, file_name)
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        yield from reader


def check_columns(folder, key):
    """Stop early with a clear message if Kaggle renamed a column."""
    file_name, cols = COLUMNS[key]
    with open(os.path.join(folder, file_name), newline="", encoding="utf-8") as f:
        header = next(csv.reader(f))
    missing = [src for _, src in cols if src not in header]
    if missing:
        sys.exit(f"{file_name}: missing columns {missing}. Header is: {header}")


def write_rows(out_folder, key, rows):
    """Write rows with the staging column names, in the staging order."""
    _, cols = COLUMNS[key]
    path = os.path.join(out_folder, f"cl_{key}.csv")
    count = 0
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow([out for out, _ in cols])
        for row in rows:
            writer.writerow([(row.get(src) or "").strip() for _, src in cols])
            count += 1
    print(f"  {path}: {count} rows")
    return count


def main(in_folder, out_folder):
    os.makedirs(out_folder, exist_ok=True)
    for key in COLUMNS:
        check_columns(in_folder, key)

    # 1. Games: keep CL, chosen seasons, played (has a score)
    games = [g for g in read_rows(in_folder, "games.csv")
             if g["competition_id"] == COMPETITION and g["season"] in SEASONS]
    game_ids = {g["game_id"] for g in games}
    print(f"Games kept: {len(games)}  per season: "
          f"{dict(sorted(Counter(g['season'] for g in games).items()))}")
    write_rows(out_folder, "games", games)

    # 2. Rows that belong to those games
    events = [r for r in read_rows(in_folder, "game_events.csv") if r["game_id"] in game_ids]
    lineups = [r for r in read_rows(in_folder, "game_lineups.csv") if r["game_id"] in game_ids]
    apps = [r for r in read_rows(in_folder, "appearances.csv") if r["game_id"] in game_ids]
    write_rows(out_folder, "game_events", events)
    write_rows(out_folder, "game_lineups", lineups)
    write_rows(out_folder, "appearances", apps)

    # 3. Clubs and players we actually need
    club_ids = {g["home_club_id"] for g in games} | {g["away_club_id"] for g in games}
    clubs = [c for c in read_rows(in_folder, "clubs.csv") if c["club_id"] in club_ids]
    write_rows(out_folder, "clubs", clubs)

    player_ids = {r["player_id"] for r in events + lineups + apps if r.get("player_id")}
    players = [p for p in read_rows(in_folder, "players.csv") if p["player_id"] in player_ids]
    write_rows(out_folder, "players", players)

    write_rows(out_folder, "competitions", read_rows(in_folder, "competitions.csv"))

    # 4. Templates for the manual enrichment (Day 3)
    ref_count = Counter(g["referee"].strip() for g in games if g["referee"].strip())
    with open(os.path.join(out_folder, "referee_country_template.csv"), "w",
              newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["referee_name", "matches", "country_name", "source_url"])
        for name, n in ref_count.most_common():
            w.writerow([name, n, "", ""])

    known_clubs = {c["club_id"] for c in clubs}
    club_names = {}
    for g in games:
        club_names[g["home_club_id"]] = g["home_club_name"]
        club_names[g["away_club_id"]] = g["away_club_name"]
    missing = sorted(cid for cid in club_ids if cid not in known_clubs)
    with open(os.path.join(out_folder, "club_country_template.csv"), "w",
              newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["club_id", "club_name", "country_name", "source_url"])
        for cid in missing:
            w.writerow([cid, club_names.get(cid, ""), "", ""])

    seats = {c["stadium_name"].strip(): c["stadium_seats"] for c in clubs}
    stadium_count = Counter(g["stadium"].strip() for g in games if g["stadium"].strip())
    with open(os.path.join(out_folder, "stadium_capacity_template.csv"), "w",
              newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["stadium_name", "matches", "capacity_from_clubs", "capacity", "source_url"])
        for name, n in stadium_count.most_common():
            w.writerow([name, n, seats.get(name, ""), seats.get(name, ""), ""])

    # 5. Summary you paste into your notes
    print("\nSUMMARY")
    print(f"  referees to enrich : {len(ref_count)}")
    print(f"  clubs missing      : {len(missing)} (become stub clubs)")
    print(f"  players missing    : {len(player_ids - {p['player_id'] for p in players})} (stubs from lineups)")
    print(f"  stadiums           : {len(stadium_count)}  (capacity known for "
          f"{sum(1 for s in stadium_count if seats.get(s))})")
    print(f"  card events        : {sum(1 for e in events if e['type'] == 'Cards')}")
    print(f"  total rows written : {len(games) + len(events) + len(lineups) + len(apps)}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: python filter_transfermarkt.py <kaggle folder> <output folder>")
    main(sys.argv[1], sys.argv[2])
