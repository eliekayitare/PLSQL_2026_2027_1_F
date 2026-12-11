"""Chart helpers. Every chart is built from a DataFrame that came from an
Oracle view - nothing is hard-coded. Colours follow the SokoTrust palette; the
series colours were checked for contrast on white and for colour-blind readers."""
import pandas as pd
import plotly.express as px
import streamlit as st

from ui import empty, is_code, label, words

SERIES = ["#2E7D55", "#C28A24", "#3B6EA5", "#B0472F"]
SEQ_GREEN = ["#C9DCCB", "#86B394", "#4C8F68", "#2E7D55", "#263F32"]
INK, TEXT_2 = "#282D29", "#5F6A62"


def _no_data(df, title):
    if df is None or df.empty:
        empty(title, "There is no data for this chart yet.", "bar_chart")
        return True
    return False


def _readable(df, *cols):
    """Turn codes such as RESPONSE_DEADLINE_MISSED into words for axis and legend text."""
    return df.assign(**{c: df[c].map(words) for c in cols if c and is_code(c)})


def _labels(df):
    return {c: label(c) for c in df.columns}


def _show(fig, height):
    fig.update_layout(
        height=height, margin=dict(l=14, r=26, t=52, b=14), plot_bgcolor="rgba(0,0,0,0)",
        paper_bgcolor="rgba(0,0,0,0)", font=dict(size=13, family="Manrope, sans-serif", color=INK),
        title=dict(font=dict(size=15, color="#263F32"), x=0.015), legend_title_text="",
        legend=dict(orientation="h", y=-0.18, x=0), hoverlabel=dict(bgcolor="white", font_size=12),
        bargap=0.3, barcornerradius=4,
    )
    fig.update_xaxes(showgrid=False, linecolor="#CBD3CB", tickfont=dict(color=TEXT_2))
    fig.update_yaxes(gridcolor="#EBEEE8", zeroline=False, tickfont=dict(color=TEXT_2))
    st.plotly_chart(fig, width="stretch", config={"displayModeBar": False})


def bar(df, x, y, title, horizontal=False, height=340):
    if _no_data(df, title):
        return
    df = _readable(df, x)
    kw = dict(title=title, text=y, labels=_labels(df), color_discrete_sequence=SERIES)
    if horizontal:
        fig = px.bar(df, x=y, y=x, orientation="h", **kw)
        fig.update_yaxes(autorange="reversed", title="")
    else:
        fig = px.bar(df.assign(**{x: df[x].astype(str).str.replace(" (", "<br>(")}), x=x, y=y, **kw)
        fig.update_xaxes(title="")
    fig.update_traces(marker_line_width=0, textposition="outside", cliponaxis=False, texttemplate="%{text:,}",
                      textfont_color=INK)
    _show(fig, height)


def monthly_bar(df, x, y, title, height=340):
    """One bar per month; the exact values are in the tooltip."""
    if _no_data(df, title):
        return
    fig = px.bar(df, x=x, y=y, title=title, labels=_labels(df), color_discrete_sequence=SERIES)
    fig.update_traces(marker_line_width=0)
    first, last = df[x].min(), df[x].max()
    if last - first < pd.Timedelta(days=150):      # few months: show half a year, so one bar does not fill the chart
        fig.update_traces(width=15 * 24 * 3600 * 1000)
        fig.update_xaxes(range=[last - pd.Timedelta(days=170), last + pd.Timedelta(days=20)])
    if last - first < pd.Timedelta(days=400):
        fig.update_xaxes(dtick="M1")
    fig.update_xaxes(title="", tickformat="%b\n%Y", tickangle=0)
    _show(fig, height)


def line(df, x, y, title, color=None, height=340):
    if _no_data(df, title):
        return
    if color:
        df = df.assign(**{color: df[color].map(lambda v: label(v) if "_" in str(v) else v)})
    fig = px.line(df, x=x, y=y, color=color, title=title, markers=True, labels=_labels(df),
                  color_discrete_sequence=SERIES)
    fig.update_traces(line_width=2, marker_size=8)
    fig.update_xaxes(title="")
    first, last = df[x].min(), df[x].max()
    if pd.api.types.is_datetime64_any_dtype(df[x]) and last - first < pd.Timedelta(hours=1):
        fig.update_xaxes(range=[first - pd.Timedelta(hours=12), last + pd.Timedelta(hours=12)])
    fig.update_layout(hovermode="x unified")
    _show(fig, height)


def sequential_bar(df, x, y, title, height=340):
    """Magnitude encoded with one hue light->dark (e.g. late % by district)."""
    if _no_data(df, title):
        return
    fig = px.bar(df, x=y, y=x, orientation="h", color=y, title=title, labels=_labels(df),
                 color_continuous_scale=SEQ_GREEN)
    fig.update_yaxes(autorange="reversed", title="")
    fig.update_layout(coloraxis_showscale=False)
    _show(fig, height)


def donut(df, names, values, title, height=340):
    """Share of a few groups (4 at most, so the colours stay distinct)."""
    if _no_data(df, title):
        return
    df = _readable(df, names)
    fig = px.pie(df, names=names, values=values, title=title, hole=0.62, labels=_labels(df),
                 color_discrete_sequence=SERIES)
    fig.update_traces(textinfo="percent", textposition="outside", marker_line=dict(color="#fff", width=2))
    _show(fig, height)
