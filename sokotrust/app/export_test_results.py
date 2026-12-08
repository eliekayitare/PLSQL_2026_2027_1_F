"""Export the latest TEST_RESULTS run to docs/test_results.csv and docs/test_results.md
(for the final report). Run as the schema owner:  python app/export_test_results.py"""
import os

import oracledb
import pandas as pd

conn = oracledb.connect(user=os.getenv("SOKO_OWNER_USER", "sokotrust"),
                        password=os.getenv("SOKO_OWNER_PASSWORD", "SokoTrust#2026"),
                        dsn=os.getenv("SOKO_DB_DSN", "localhost:1521/FREEPDB1"))
sql = """SELECT test_id, test_area, description, expected_result, actual_result, status, executed_at
           FROM test_results WHERE test_run_id = (SELECT MAX(test_run_id) FROM test_results) ORDER BY executed_at"""
df = pd.read_sql(sql, conn)
df.columns = [c.lower() for c in df.columns]
out = os.path.join(os.path.dirname(__file__), "..", "docs")
df.to_csv(os.path.join(out, "test_results.csv"), index=False)
with open(os.path.join(out, "test_results.md"), "w", encoding="utf-8") as f:
    f.write(f"# Test results (run executed {df.executed_at.min()})\n\n")
    f.write(f"**{(df.status == 'PASS').sum()} PASS / {(df.status == 'FAIL').sum()} FAIL of {len(df)} tests**\n\n")
    f.write("| Test ID | Area | Description | Expected | Actual | Status |\n|---|---|---|---|---|---|\n")
    for r in df.itertuples():
        cells = [str(x).replace("|", "/").replace("\n", " ") for x in
                 (r.test_id, r.test_area, r.description, r.expected_result, r.actual_result, r.status)]
        f.write("| " + " | ".join(cells) + " |\n")
print(df.status.value_counts().to_string())
