# test: python can read the views of the database
from db import connect

conn = connect()
cur = conn.cursor()
cur.execute("select count(*) from v_coverage_history")
print("rows in v_coverage_history:", cur.fetchone()[0])
cur.execute("select country, year, dtp3_coverage from v_latest_gap where iso3 = 'RWA'")
print("rwanda latest:", cur.fetchone())
conn.close()
