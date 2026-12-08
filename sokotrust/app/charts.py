"""Chart helpers. Every chart is built from a DataFrame that came from an
Oracle view - nothing is hard-coded. Palette: validated reference palette
(categorical slot order fixed; single-hue sequential ramp for magnitude)."""
import plotly.express as px
import streamlit as st

SERIES = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]
SEQ_BLUE = ["#cfe2fa", "#9cc4f3", "#5e9eea", "#257de0", "#1a5aa6", "#103a6d"]
TEXT_2 = "#666666"


def _style(fig, height=340):
    fig.update_layout(
        height=height, margin=dict(l=10, r=10, t=40, b=10), plot_bgcolor="rgba(0,0,0,0)",
        paper_bgcolor="rgba(0,0,0,0)", font=dict(size=13), legend_title_text="",
        hoverlabel=dict(bgcolor="white", font_size=12), bargap=0.25,
    )
    fig.update_xaxes(showgrid=False, linecolor="#d0d0d0", tickfont=dict(color=TEXT_2))
    fig.update_yaxes(gridcolor="#eeeeee", zeroline=False, tickfont=dict(color=TEXT_2))
    return fig


def bar(df, x, y, title, horizontal=False, height=340, text=None):
    if df.empty:
        st.info(f"{title}: no data in the database yet.")
        return
    if horizontal:
        fig = px.bar(df, x=y, y=x, orientation="h", title=title, text=text,
                     color_discrete_sequence=[SERIES[0]])
        fig.update_yaxes(autorange="reversed")
    else:
        fig = px.bar(df, x=x, y=y, title=title, text=text, color_discrete_sequence=[SERIES[0]])
    fig.update_traces(marker_line_width=0)
    st.plotly_chart(_style(fig, height), use_container_width=True)


def grouped_bar(df, x, y, color, title, height=340):
    if df.empty:
        st.info(f"{title}: no data in the database yet.")
        return
    fig = px.bar(df, x=x, y=y, color=color, barmode="group", title=title, color_discrete_sequence=SERIES)
    st.plotly_chart(_style(fig, height), use_container_width=True)


def line(df, x, y, title, color=None, height=340, dash_col=None):
    if df.empty:
        st.info(f"{title}: no data in the database yet.")
        return
    fig = px.line(df, x=x, y=y, color=color, title=title, markers=True, color_discrete_sequence=SERIES,
                  line_dash=dash_col)
    fig.update_traces(line_width=2, marker_size=8)
    fig.update_layout(hovermode="x unified")
    st.plotly_chart(_style(fig, height), use_container_width=True)


def sequential_bar(df, x, y, title, height=340):
    """Magnitude encoded with one hue light->dark (e.g. late % by district)."""
    if df.empty:
        st.info(f"{title}: no data in the database yet.")
        return
    fig = px.bar(df, x=y, y=x, orientation="h", color=y, title=title, color_continuous_scale=SEQ_BLUE)
    fig.update_yaxes(autorange="reversed")
    fig.update_layout(coloraxis_showscale=False)
    st.plotly_chart(_style(fig, height), use_container_width=True)


def _fmt(v):
    if v is None:
        return "-"
    try:
        f = float(v)
    except (TypeError, ValueError):
        return str(v)
    return f"{f:,.0f}" if f.is_integer() else f"{f:,.1f}"


def kpi_row(items):
    cols = st.columns(len(items))
    for col, (label, value) in zip(cols, items):
        col.metric(label, _fmt(value))
