#!/usr/bin/env python
"""
Render docs/demo_output.txt (SQL*Plus console output) as PNG screenshots.

This is only a presentation helper: it lets the README and report show the
Option B PL/SQL interface without asking the reader to run the demo first.

Usage:
    python scripts/render_console.py
"""

import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PROJECT = Path(__file__).resolve().parent.parent
INPUT = PROJECT / "docs" / "screenshots_source.txt"
LEGACY_INPUT = PROJECT / "docs" / "demo_output.txt"
AI_INPUT = PROJECT / "docs" / "ai_output.txt"
OUT = PROJECT / "docs" / "charts"

BG = "#1e1e1e"
BAR = "#2d2d2d"
FG = "#d4d4d4"
ACCENT = "#4ec9b0"
MUTED = "#808080"
FONT_CANDIDATES = [
    r"C:\Windows\Fonts\consola.ttf",
    r"C:\Windows\Fonts\cour.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
]


def load_font(size=17):
    for path in FONT_CANDIDATES:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def clean_lines(text):
    text = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", text)
    lines = []
    for raw in text.splitlines():
        line = raw.replace("\t", "    ").rstrip()
        lines.append(line)
    # collapse runs of blank lines
    out = []
    blank = 0
    for line in lines:
        if line.strip() == "":
            blank += 1
            if blank <= 1:
                out.append("")
        else:
            blank = 0
            out.append(line)
    return out


def trim(lines, width=190):
    return [line[:width] for line in lines]


def render(lines, title, path, max_lines=120, font_size=17):
    font = load_font(font_size)
    small = load_font(max(12, font_size - 4))
    probe = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    char_w = probe.textlength("M", font=font)
    line_h = font_size + 7
    width = int(max(900, min(char_w * 192 + 36, 2600)))
    body = lines[:max_lines]
    height = 62 + line_h * max(1, len(body)) + 26

    img = Image.new("RGB", (width, height), BG)
    d = ImageDraw.Draw(img)

    # title bar
    d.rectangle([0, 0, width, 40], fill=BAR)
    for i, color in enumerate(("#ff5f56", "#ffbd2e", "#27c93f")):
        d.ellipse([18 + i * 24, 14, 32 + i * 24, 28], fill=color)
    d.text((110, 11), title, font=small, fill=MUTED)

    y = 58
    for line in body:
        color = FG
        stripped = line.strip()
        if stripped.startswith("=" * 10) or stripped.startswith("#" * 10):
            color = "#569cd6"
        elif stripped.startswith(("Q1.", "Q2.", "Q3.", "Q4.", "Q5.",
                                  "RUN ", "FORECAST ", "ETL ", "TOP ",
                                  "SECURITY", "SYSTEM ")):
            color = ACCENT
        elif "PASS" in stripped or "HIGH_RISK" in stripped:
            color = "#ce9178"
        d.text((18, y), line, font=font, fill=color)
        y += line_h

    img.save(path)
    print(f"  wrote {path}")


def find_section(lines, marker, before=3, after=30):
    for i, line in enumerate(lines):
        if marker.lower() in line.lower():
            start = max(0, i - before)
            return lines[start:start + after]
    return lines[:after]


def main():
    source = INPUT if INPUT.exists() else LEGACY_INPUT
    if not source.exists():
        raise SystemExit(
            f"Missing {INPUT} (or {LEGACY_INPUT}). "
            "Run scripts/capture_readonly.sql or sql/run_all.sql first."
        )
    OUT.mkdir(parents=True, exist_ok=True)
    source_text = source.read_text(encoding="utf-8", errors="replace").lstrip("\ufeff")
    lines = trim(clean_lines(source_text))

    render(lines, "WaterLossGuard - SQL*Plus demo output",
           OUT / "09_demo_console.png", max_lines=75)

    sections = [
        ("ETL QUALITY REPORT", "ETL load/reject report", "10_demo_etl.png", 26),
        ("TOP 10 ZONES BY AVERAGE LOSS", "KPIs and worst-zone trend", "11_demo_kpis.png", 38),
        ("FORECAST COMPARISON - NEXT PERIOD", "Two-method forecast comparison", "12_demo_forecast.png", 32),
        ("Q1. ZONES/PERIODS", "Proposal questions Q1-Q2", "13_demo_answers.png", 38),
        ("Q4. ETL LOADED", "Proposal questions Q4-Q5", "14_demo_answers2.png", 34),
        ("SECURITY AND BUSINESS-RULE TESTS", "Security and business-rule proof", "15_demo_security.png", 34),
        ("VERIFICATION COUNTS", "Current verification counts", "16_verify_counts.png", 18),
    ]
    for marker, title, name, count in sections:
        render(find_section(lines, marker, after=count), title,
               OUT / name, max_lines=count)

    if AI_INPUT.exists():
        ai_text = AI_INPUT.read_text(
            encoding="utf-8", errors="replace"
        ).lstrip("\ufeff")
        ai_lines = trim(clean_lines(ai_text), width=150)
        render(ai_lines, "WaterLossGuard - read-only AI assistant (offline)",
               OUT / "17_ai_offline.png", max_lines=30, font_size=16)


if __name__ == "__main__":
    main()
