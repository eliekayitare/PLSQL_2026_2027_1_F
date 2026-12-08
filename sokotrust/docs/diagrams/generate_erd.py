"""Generate the ER diagram from database/01_tables.sql (single source of truth).
Outputs: docs/diagrams/sokotrust_erd.dot/.svg/.png (Graphviz) and sokotrust_erd.mmd (Mermaid).
Run: python docs/diagrams/generate_erd.py   (needs Graphviz 'dot' on PATH for the images)"""
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
DDL = os.path.join(HERE, "..", "..", "database", "01_tables.sql")

GROUPS = {
    "Access control": ["roles", "users", "user_roles"],
    "Sellers & licences (Rule 1)": ["sellers", "seller_licences", "districts", "region_map"],
    "Commerce (Rules 6, 7)": ["customers", "products", "orders", "order_items", "payments", "refunds"],
    "Complaints & reviews (Rules 2-5)": ["complaints", "reviews", "suspicious_review_flags"],
    "Compliance (Rule 8)": ["violation_types", "violations", "compliance_alerts", "compliance_decisions", "trust_scores"],
    "Audit, evidence, prediction": ["audit_logs", "evidence_records", "prediction_runs", "predictions", "system_config",
                                    "test_results"],
}
FILL = ["#e8f1fc", "#fdeee6", "#e0f6f1", "#fdf3dc", "#fce9f1", "#efecfc"]


def parse():
    sql = open(DDL, encoding="utf-8").read()
    sql = re.sub(r"--[^\n]*", "", sql)
    tables = {}
    for m in re.finditer(r"CREATE TABLE (\w+) \((.*?)\n\);", sql, re.S):
        name, body = m.group(1).lower(), m.group(2)
        cols, pks, fks = [], set(), []
        for raw in body.split("\n"):
            line = raw.strip().rstrip(",")
            if not line:
                continue
            fk = re.search(r"FOREIGN\s+KEY\s*\((\w+)\)\s*REFERENCES\s+(\w+)\s*\((\w+)\)", line, re.I)
            if fk:
                fks.append((fk.group(1).lower(), fk.group(2).lower()))
                continue
            pk = re.search(r"CONSTRAINT\s+\w+\s+PRIMARY\s+KEY\s*\(([\w, ]+)\)", line, re.I)
            if pk and line.upper().startswith("CONSTRAINT"):
                pks.update(c.strip().lower() for c in pk.group(1).split(","))
                continue
            if re.match(r"(CONSTRAINT|AND|OR)\b|\(", line, re.I):
                continue
            cm = re.match(r"(\w+)\s+([A-Z0-9_]+(?:\([\d, ]+\))?)", line)
            if cm and cm.group(1).upper() not in ("CONSTRAINT",):
                cols.append((cm.group(1).lower(), cm.group(2)))
                if "PRIMARY KEY" in line.upper():
                    pks.add(cm.group(1).lower())
        tables[name] = {"cols": cols, "pks": pks, "fks": fks}
    return tables


def dot(tables):
    out = ['digraph SokoTrust {', '  graph [rankdir=LR, splines=true, nodesep=0.35, ranksep=1.0, fontname="Helvetica", '
           'label="SokoTrust - Entity Relationship Diagram (generated from 01_tables.sql)", labelloc=t, fontsize=20];',
           '  node [shape=plain, fontname="Helvetica", fontsize=10];', '  edge [color="#666666", arrowhead=crow, arrowtail=tee, dir=both];']
    for gi, (gname, members) in enumerate(GROUPS.items()):
        out.append(f'  subgraph cluster_{gi} {{ label="{gname}"; style="rounded"; color="#bbbbbb"; fontsize=12;')
        for t in members:
            if t not in tables:
                continue
            info = tables[t]
            fkcols = {c for c, _ in info["fks"]}
            rows = [f'<tr><td bgcolor="{FILL[gi]}" colspan="2"><b>{t.upper()}</b></td></tr>']
            for c, typ in info["cols"]:
                tag = "PK " if c in info["pks"] else ""
                tag += "FK" if c in fkcols else ""
                name = f"<u>{c}</u>" if c in info["pks"] else c
                rows.append(f'<tr><td align="left">{name}</td><td align="left"><font color="#666666">{tag.strip() or typ.lower()}'
                            f'</font></td></tr>')
            out.append(f'    {t} [label=<<table border="0" cellborder="1" cellspacing="0" cellpadding="3">{"".join(rows)}</table>>];')
        out.append("  }")
    for t, info in tables.items():
        for col, parent in info["fks"]:
            out.append(f'  {parent} -> {t} [tooltip="{t}.{col} -> {parent}"];')
    out.append("}")
    return "\n".join(out)


def mermaid(tables):
    lines = ["erDiagram"]
    for t, info in tables.items():
        for col, parent in info["fks"]:
            lines.append(f'    {parent.upper()} ||--o{{ {t.upper()} : "{col}"')
    for t, info in tables.items():
        lines.append(f"    {t.upper()} {{")
        fkcols = {c for c, _ in info["fks"]}
        for c, typ in info["cols"]:
            key = "PK" if c in info["pks"] else ("FK" if c in fkcols else "")
            typ_clean = re.sub(r"\(.*?\)", "", typ).lower()
            lines.append(f"        {typ_clean} {c} {key}".rstrip())
        lines.append("    }")
    return "\n".join(lines)


if __name__ == "__main__":
    t = parse()
    open(os.path.join(HERE, "sokotrust_erd.dot"), "w").write(dot(t))
    open(os.path.join(HERE, "sokotrust_erd.mmd"), "w").write(mermaid(t))
    for fmt in ("svg", "png"):
        subprocess.run(["dot", f"-T{fmt}", "-Gdpi=110", os.path.join(HERE, "sokotrust_erd.dot"),
                        "-o", os.path.join(HERE, f"sokotrust_erd.{fmt}")], check=False)
    n_fk = sum(len(v["fks"]) for v in t.values())
    print(f"{len(t)} tables, {n_fk} foreign keys")
    for k, v in t.items():
        print(f"  {k:24} cols={len(v['cols']):2} pk={sorted(v['pks'])} fks={v['fks']}")


def overview(tables):
    """Compact entity-only diagram for slides."""
    out = ['digraph Overview {', '  graph [rankdir=LR, fontname="Helvetica", nodesep=0.3, ranksep=0.7, '
           'label="SokoTrust - entity overview", labelloc=t, fontsize=18];',
           '  node [shape=box, style="rounded,filled", fontname="Helvetica", fontsize=11, color="#999999"];',
           '  edge [color="#777777", arrowhead=crow, arrowtail=tee, dir=both];']
    for gi, (gname, members) in enumerate(GROUPS.items()):
        out.append(f'  subgraph cluster_{gi} {{ label="{gname}"; style=rounded; color="#bbbbbb";')
        for t in members:
            if t in tables and t != "test_results":
                out.append(f'    {t} [label="{t.upper()}", fillcolor="{FILL[gi]}"];')
        out.append("  }")
    seen = set()
    for t, info in tables.items():
        for _, parent in info["fks"]:
            if (parent, t) not in seen and parent != t:
                seen.add((parent, t))
                out.append(f"  {parent} -> {t};")
    out.append("}")
    return "\n".join(out)


if __name__ == "__main__":
    p = os.path.join(HERE, "sokotrust_erd_overview.dot")
    open(p, "w").write(overview(parse()))
    subprocess.run(["dot", "-Tpng", "-Gdpi=130", p, "-o", p.replace(".dot", ".png")], check=False)
    subprocess.run(["dot", "-Tsvg", p, "-o", p.replace(".dot", ".svg")], check=False)
