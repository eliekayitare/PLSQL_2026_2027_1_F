"""Convert GLOBOCAN Cancer Tomorrow PDF tables to CSV.

This only changes the file format. The PDF wraps text inside narrow
columns, so cells come out split over several lines ("Brea\\nst",
"202\\n4", "Congo,\\nRepublic\\nof"), and a cell that crosses a page
break comes out as a separate, mostly empty row. This script joins
those pieces back together. No rows are removed, merged or corrected
beyond that; data problems are left for the PL/SQL cleaning step.

Usage: python pdf_to_csv.py in1.pdf out1.csv [in2.pdf out2.csv ...]
"""
import csv
import sys

import pdfplumber

HEADER = ["cancer_id", "cancer_label", "population_id", "population",
          "sex", "type", "cases_base_2024", "year", "prediction",
          "risk_change", "risk_percentage"]
TEXT_COLS = {1, 3}
# Lower-case pieces that are whole words, so they need a space before them.
WHOLE_WORDS = {"of", "of the", "and", "uteri", "d'Ivoire"}


def join_text(left, right):
    """Join two pieces of a wrapped text cell, deciding whether the line
    break was a real space or a word cut in the middle."""
    if not left:
        return right
    if not right:
        return left
    first = right.split()[0]
    mid_word = left.endswith("-") or (right[0].islower() and first not in WHOLE_WORDS and right not in WHOLE_WORDS)
    return left + ("" if mid_word else " ") + right


def unwrap(cell, is_text):
    pieces = [p.strip() for p in (cell or "").split("\n")]
    if not is_text:
        return "".join(pieces)          # numbers: "202\n4" -> "2024"
    out = ""
    for p in pieces:
        out = join_text(out, p)
    return out


def convert(pdf_path, csv_path):
    rows, page_break_fixes = [], 0
    with pdfplumber.open(pdf_path) as pdf:
        for page in pdf.pages:
            for table in page.extract_tables():
                for raw in table:
                    cells = [unwrap(c, i in TEXT_COLS) for i, c in enumerate(raw)]
                    if cells[0].lower().startswith("cance"):    # header repeated on each page
                        continue
                    if not cells[0] and rows:                    # rest of a cell cut by a page break
                        for i in TEXT_COLS:
                            rows[-1][i] = join_text(rows[-1][i], cells[i])
                        page_break_fixes += 1
                        continue
                    rows.append(cells)
    with open(csv_path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(HEADER)
        w.writerows(rows)
    return len(rows), page_break_fixes


if __name__ == "__main__":
    for pdf_path, csv_path in zip(sys.argv[1::2], sys.argv[2::2]):
        n, fixes = convert(pdf_path, csv_path)
        print(f"{csv_path}: {n} rows ({fixes} page-break pieces rejoined)")
