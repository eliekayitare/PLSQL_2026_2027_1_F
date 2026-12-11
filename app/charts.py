""" Charts for the website and the notebook


The numbers come from PL/SQL (pkg_reports, pkg_forecast); this file only draws them. Functions return a Figure so Streamlit (st.pyplot) and Jupyter can both show it
"""

from matplotlib.figure import Figure

import db

#  chart name in pkg_reports.fn_chart_data -> (title, y-axis label)

CHARTS = {
    "WITHDRAWAL_BY_PRESENTATION": ("Withdrawal rate by presentation", "% of students who withdrew"),
    "SCORE_BY_TYPE": ("Average score by assessment type", "Average score"),
    "LATE_BY_COURSE": ("Late submissions by course", "% submitted after the deadline"),
    "RISK_LEVELS": ("Students per risk level", "Students"),
    "WITHDRAWAL_BY_RISK": ("Withdrawal rate per risk level", "% who withdrew"),
}


BLUE, ORANGE, DARK, GREY = "#2f6f9f", "#c2410c", "#1f2937", "#6b7280"

def bar_chart(df, title, ylabel):
    """Bar chart of a two-column result: category and metric."""

    fig = Figure(figsize=(8,4))
    ax=fig.subplots()
    ax.bar(df["category"].astype(str), df["metric"], color=BLUE)
    ax.set_title(title)
    ax.set_ylabel(ylabel)
    ax.tick_params(axis="x", rotation=45)
    for label in ax.get_xticklabels():
        label.set_ha("right")
    fig.tight_layout()
    return fig

def chart(conn, user, name):
    """Get one chart's data from PL/SQL and draw it. Returns (figure, data)"""
    title, ylabel = CHARTS[name]
    df = db.query(conn, "pkg_reports.fn_chart_data", user, name)
    return bar_chart(df, title, ylabel), df

def forecast_chart(series, title, reveal_actual=False):
    """Weekly withdrawals with both forecasts (series = pkg_forecast.fn_series).

    Weeks marked FUTURE are after the present day. With reveal_actual=True the
    chart also draws what really happened in those weeks.
    """
    history = series[series["phase"] == "HISTORY"]
    future = series[series["phase"] == "FUTURE"]
    present_week = int(history["week_no"].max())

    fig = Figure(figsize=(9, 4.5))
    ax = fig.subplots()
    ax.plot(history["week_no"], history["actual_withdrawals"], marker="o", color=DARK, label="Actual (history)")
    ax.plot(series["week_no"], series["forecast_moving_avg"], linestyle="--", color=BLUE, label="Moving average")
    ax.plot(series["week_no"], series["forecast_trend"], linestyle="--", color=ORANGE, label="Linear trend")
    if reveal_actual and not future.empty:
        joined = series[series["week_no"] >= present_week]
        ax.plot(joined["week_no"], joined["actual_withdrawals"], marker="o", linestyle=":", color=GREY,
                label="What really happened")
    ax.axvline(present_week + 0.5, color=GREY, linestyle=":")
    ax.set_title(title)
    ax.set_xlabel("Week of the presentation (dotted line = present day)")
    ax.set_ylabel("Withdrawals per week")
    ax.legend()
    fig.tight_layout()
    return fig

