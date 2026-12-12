"""Altair charts for the dashboard, in the same colours as charts/*.svg."""

from __future__ import annotations

import altair as alt
import pandas as pd

BLUE, ORANGE, AQUA = "#257de0", "#f47230", "#00b894"
OUTCOME_COLORS = {"Passed": BLUE, "Withdrew": ORANGE, "Failed": AQUA}


def _outcome_long(frame: pd.DataFrame, label: str, order: list) -> pd.DataFrame:
    long = frame.melt(
        id_vars=[label, "students"],
        value_vars=["pass_rate_pct", "withdraw_rate_pct", "fail_rate_pct"],
        var_name="outcome", value_name="pct",
    )
    long["outcome"] = long["outcome"].map(
        {"pass_rate_pct": "Passed", "withdraw_rate_pct": "Withdrew", "fail_rate_pct": "Failed"}
    )
    long[label] = pd.Categorical(long[label], categories=order, ordered=True)
    return long


def outcome_bars(frame: pd.DataFrame, label: str, title: str, label_title: str,
                 outcomes: tuple = ("Passed", "Withdrew")) -> alt.Chart:
    """Grouped horizontal bars: % passed / withdrew for each group, in sort order."""
    frame = frame.sort_values("sort_order")
    order = list(frame[label])
    long = _outcome_long(frame, label, order)
    long = long[long["outcome"].isin(outcomes)]
    colors = [OUTCOME_COLORS[o] for o in outcomes]
    base = alt.Chart(long, title=title)
    bars = base.mark_bar(cornerRadiusEnd=4).encode(
        y=alt.Y(f"{label}:N", sort=order, title=label_title),
        yOffset=alt.YOffset("outcome:N", sort=list(outcomes)),
        x=alt.X("pct:Q", title="% of students", scale=alt.Scale(domain=[0, 100])),
        color=alt.Color("outcome:N", sort=list(outcomes),
                        scale=alt.Scale(domain=list(outcomes), range=colors),
                        legend=alt.Legend(title=None, orient="top")),
        tooltip=[alt.Tooltip(f"{label}:N", title=label_title),
                 alt.Tooltip("outcome:N", title="Outcome"),
                 alt.Tooltip("pct:Q", title="% of students", format=".1f"),
                 alt.Tooltip("students:Q", title="Students", format=",")],
    )
    text = base.mark_text(align="left", dx=4, fontSize=11).encode(
        y=alt.Y(f"{label}:N", sort=order),
        yOffset=alt.YOffset("outcome:N", sort=list(outcomes)),
        x="pct:Q",
        text=alt.Text("pct:Q", format=".0f"),
    )
    # one step per bar: each group gets a bar per outcome
    return (bars + text).properties(height=alt.Step(18)).configure_axis(grid=False)


def single_bars(frame: pd.DataFrame, label: str, value: str, title: str,
                label_title: str, value_title: str, color: str = BLUE) -> alt.Chart:
    """One series of horizontal bars (e.g. pass rate by deprivation band)."""
    order = list(frame.sort_values("sort_order")[label]) if "sort_order" in frame else list(frame[label])
    base = alt.Chart(frame, title=title)
    bars = base.mark_bar(cornerRadiusEnd=4, color=color).encode(
        y=alt.Y(f"{label}:N", sort=order, title=label_title),
        x=alt.X(f"{value}:Q", title=value_title),
        tooltip=[alt.Tooltip(f"{label}:N", title=label_title),
                 alt.Tooltip(f"{value}:Q", title=value_title, format=".1f"),
                 alt.Tooltip("students:Q", title="Students", format=",")],
    )
    text = base.mark_text(align="left", dx=4, fontSize=11).encode(
        y=alt.Y(f"{label}:N", sort=order), x=f"{value}:Q",
        text=alt.Text(f"{value}:Q", format=".0f"),
    )
    return (bars + text).properties(height=alt.Step(26)).configure_axis(grid=False)
