import subprocess
from getpass import getpass

print("=" * 55)
print("AGRISCOPE RWANDA - ORACLE CONNECTION TEST")
print("=" * 55)

password = getpass("Enter AGRIWATCH_AI password: ")

sql = """
whenever sqlerror exit failure rollback
whenever oserror exit failure rollback

set echo off
set feedback off
set pagesize 100
set linesize 200
set markup csv on

select survey_year,
       production_records,
       sample_harvest_kg
from agriwatch.vw_season_comparison
order by survey_year;

exit success rollback
"""

result = subprocess.run(
    ["sqlplus", "-S", "-L",
     "agriwatch_ai@//localhost:1521/XEPDB1"],
    input=password + "\n" + sql,
    capture_output=True,
    text=True,
    timeout=120
)

if result.returncode != 0 or "ORA-" in result.stdout or "SP2-" in result.stdout:
    print("\nDatabase connection or query failed.")
else:
    print("\nLIVE AGRICULTURAL DATA")
    print("-" * 55)
    print(result.stdout)
    print("Oracle data retrieval successful.")