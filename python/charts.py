"""
charts.py - demo step 10: three charts, three findings
UCL Referee & Discipline Analytics - INSY 8311 - Sharangabo Marvin Joseph (29729)

Reads ONLY the read-only views (user AI_READER), draws 3 charts into the
"charts" folder and prints the finding behind each one.

Run:  pip install oracledb matplotlib
      python charts.py
"""

import os
import oracledb
import matplotlib.pyplot as plt

# ---- settings -----------------------------------------------------------
DB_USER = "AI_READER"
DB_PASSWORD = "AiReader2026"
DB_DSN = "localhost:1521/XEPDB1"
OUT = "charts"

# colours (validated colour-blind-safe pair) and greys for text and lines
BLUE, ORANGE = "#257de0", "#f47230"
INK, INK_2, GRID, AXIS = "#191919", "#666666", "#e7e7e7", "#c2c2c2"


def fetch(sql):
    """Run one SELECT and return the rows."""
    with oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN) as con:
        with con.cursor() as cur:
            cur.execute(sql)
            return cur.fetchall()


def style(ax, title, subtitle):
    """Same quiet look on every chart: light grid, no box, grey axis text."""
    ax.set_title(title, loc="left", fontsize=13, color=INK, pad=22, fontweight="bold")
    ax.text(0, 1.02, subtitle, transform=ax.transAxes, fontsize=9.5, color=INK_2)
    for side in ("top", "right", "left"):
        ax.spines[side].set_visible(False)
    ax.spines["bottom"].set_color(AXIS)
    ax.tick_params(colors=INK_2, labelsize=9, length=0)
    ax.set_axisbelow(True)


def save(fig, name):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    fig.savefig(path, dpi=150, bbox_inches="tight", facecolor="white")
    plt.close(fig)
    print("   saved", path)


# ---- chart 1: the referee matters ------------------------------------------
def chart_referees():
    rows = fetch("""
        SELECT referee, matches, cards_per_match, league_cards_per_match
        FROM   footref.v_ai_referee_stats
        ORDER  BY cards_per_match""")
    names = [f"{r[0]} ({r[1]})" for r in rows]
    rates = [float(r[2]) for r in rows]
    league = float(rows[0][3])

    fig, ax = plt.subplots(figsize=(8, max(4, 0.26 * len(rows))))
    ax.barh(names, rates, color=BLUE, height=0.6)
    ax.axvline(league, color=INK_2, linestyle="--", linewidth=1.2)
    ax.text(league, len(rows) - 0.3, f" league average {league:.2f}",
            color=INK_2, fontsize=9, va="bottom")
    ax.xaxis.grid(True, color=GRID)
    ax.set_xlabel("cards per match", color=INK_2, fontsize=9)
    style(ax, "1. The referee changes the number of cards",
          "Referees with 10+ Champions League matches (matches in brackets)")
    save(fig, "1_referee_strictness.png")

    strict, soft = rows[-1], rows[0]
    print(f"   FINDING: {strict[0]} shows {float(strict[2]):.2f} cards per match, "
          f"{soft[0]} only {float(soft[2]):.2f} - "
          f"{float(strict[2]) / float(soft[2]):.1f} times more, for the same competition.")


# ---- chart 2: away teams are carded more --------------------------------------
def chart_home_away():
    rows = fetch("""
        SELECT c.season,
               SUM(CASE WHEN c.team_side = 'HOME' THEN 1 ELSE 0 END) AS home_cards,
               SUM(CASE WHEN c.team_side = 'AWAY' THEN 1 ELSE 0 END) AS away_cards,
               (SELECT COUNT(*) FROM footref.v_ai_matches m
                WHERE  m.season = c.season AND m.status = 'PLAYED'
                AND    m.referee IS NOT NULL)                       AS matches
        FROM   footref.v_ai_cards c
        GROUP  BY c.season
        ORDER  BY c.season""")
    seasons = [r[0] + (" (MD 1-5)" if r[0] == "2026/27" else "") for r in rows]
    home = [r[1] / r[3] for r in rows]
    away = [r[2] / r[3] for r in rows]

    fig, ax = plt.subplots(figsize=(8, 4.5))
    x = range(len(rows))
    w = 0.36
    ax.bar([i - w / 2 - 0.01 for i in x], home, w, color=BLUE, label="home team")
    ax.bar([i + w / 2 + 0.01 for i in x], away, w, color=ORANGE, label="away team")
    for i in x:   # value labels, in text colour
        ax.text(i - w / 2, home[i] + 0.03, f"{home[i]:.2f}", ha="center", fontsize=8.5, color=INK)
        ax.text(i + w / 2, away[i] + 0.03, f"{away[i]:.2f}", ha="center", fontsize=8.5, color=INK)
    ax.set_xticks(list(x))
    ax.set_xticklabels(seasons)
    ax.yaxis.grid(True, color=GRID)
    ax.set_ylabel("cards per team per match", color=INK_2, fontsize=9)
    ax.legend(frameon=False, fontsize=9, labelcolor=INK_2, loc="upper left", ncol=2)
    ax.set_ylim(0, max(away + home) * 1.25)
    # the title says what the data shows, not what we hoped to see
    if all(a > h for a, h in zip(away, home)):
        title = "2. Away teams get more cards, every season"
    else:
        title = "2. Cards for home and away teams"
    style(ax, title, "Average cards per match, home vs away team")
    save(fig, "2_home_vs_away.png")

    tot_home = sum(r[1] for r in rows)
    tot_away = sum(r[2] for r in rows)
    print(f"   FINDING: away teams received {tot_away} cards against {tot_home} for home teams "
          f"({(tot_away / tot_home - 1) * 100:.0f}% more) over {len(rows)} seasons.")


# ---- chart 3: cards come late -----------------------------------------------
def chart_minutes():
    rows = fetch("""
        SELECT CASE WHEN minute <= 15 THEN 1 WHEN minute <= 30 THEN 2
                    WHEN minute <= 45 THEN 3 WHEN minute <= 60 THEN 4
                    WHEN minute <= 75 THEN 5 WHEN minute <= 90 THEN 6
                    ELSE 7 END AS period,
               COUNT(*) AS cards
        FROM   footref.v_ai_cards
        WHERE  minute IS NOT NULL
        GROUP  BY CASE WHEN minute <= 15 THEN 1 WHEN minute <= 30 THEN 2
                       WHEN minute <= 45 THEN 3 WHEN minute <= 60 THEN 4
                       WHEN minute <= 75 THEN 5 WHEN minute <= 90 THEN 6
                       ELSE 7 END
        ORDER  BY period""")
    labels = {1: "1-15", 2: "16-30", 3: "31-45+", 4: "46-60",
              5: "61-75", 6: "76-90", 7: "90+ / ET"}
    names = [labels[r[0]] for r in rows]
    cards = [r[1] for r in rows]
    total = sum(cards)

    fig, ax = plt.subplots(figsize=(8, 4.5))
    ax.bar(names, cards, color=BLUE, width=0.6)
    for i, n in enumerate(cards):
        ax.text(i, n + total * 0.005, f"{n / total * 100:.0f}%", ha="center", fontsize=8.5, color=INK)
    ax.yaxis.grid(True, color=GRID)
    ax.set_ylabel("cards", color=INK_2, fontsize=9)
    ax.set_xlabel("minute of the match", color=INK_2, fontsize=9)
    second_half = sum(n for p, n in rows if p >= 4)
    title = ("3. Cards come late in the match" if second_half > total / 2
             else "3. When in the match cards are shown")
    style(ax, title, f"All {total} cards by 15-minute period (% of all cards)")
    save(fig, "3_cards_by_minute.png")

    print(f"   FINDING: {second_half / total * 100:.0f}% of all cards are shown in the second half; "
          f"the busiest period is {names[cards.index(max(cards))]}.")


if __name__ == "__main__":
    print("Charts from the read-only views (user AI_READER):")
    chart_referees()
    chart_home_away()
    chart_minutes()
    print("Done - open the 'charts' folder.")
