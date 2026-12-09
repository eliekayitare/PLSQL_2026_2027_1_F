import os
import pandas as pd
import oracledb

DB_USER = "rhf_msts_admin"
DB_PASS = "RwandaHealth2026#"
DB_DSN  = "localhost:1521/XEPDB1"  # Change XEPDB1 to FREEPDB1 if using Oracle 23ai Free

DATA_DIR = os.path.join(os.path.dirname(__file__), "..", "data")

conn = oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)
cur = conn.cursor()

for tbl in ["STG_HEALTH_FACILITIES", "STG_DISTRICT_ACCESS", "STG_HEALTH_INDICATORS"]:
    cur.execute(f"TRUNCATE TABLE {tbl}")

# 1. Load rwanda.csv (1,359 rows)
df_fac = pd.read_csv(os.path.join(DATA_DIR, "rwanda.csv"), low_memory=False)
fac_rows = [
    (
        None if pd.isna(r["X"]) else float(r["X"]),
        None if pd.isna(r["Y"]) else float(r["Y"]),
        None if pd.isna(r["osm_id"]) else int(r["osm_id"]),
        None if pd.isna(r["osm_type"]) else str(r["osm_type"]),
        None if pd.isna(r["amenity"]) else str(r["amenity"]),
        None if pd.isna(r["healthcare"]) else str(r["healthcare"]),
        None if pd.isna(r["name"]) else str(r["name"])[:200],
        None if pd.isna(r["operator_type"]) else str(r["operator_type"])[:60],
        None if pd.isna(r["dispensing"]) else str(r["dispensing"])[:50],
        None if pd.isna(r["emergency"]) else str(r["emergency"])[:20],
        None if pd.isna(r["uuid"]) else str(r["uuid"])[:60],
    )
    for _, r in df_fac.iterrows()
]
cur.executemany("""
    INSERT INTO stg_health_facilities
    (x_lon, y_lat, osm_id, osm_type, amenity, healthcare, facility_name, operator_type, dispensing, emergency, uuid)
    VALUES (:1, :2, :3, :4, :5, :6, :7, :8, :9, :10, :11)
""", fac_rows)
print(f"Staged STG_HEALTH_FACILITIES: {len(fac_rows)} rows")

# 2. Load RWA_hospitals_access_long.csv + RWA_primary_healthcare_access_long.csv (5,172 rows)
df_acc = pd.concat([
    pd.read_csv(os.path.join(DATA_DIR, "RWA_hospitals_access_long.csv")),
    pd.read_csv(os.path.join(DATA_DIR, "RWA_primary_healthcare_access_long.csv"))
], ignore_index=True)

acc_rows = [
    (
        str(r["name"]),
        None if pd.isna(r["iso"]) else str(r["iso"]),
        str(r["id"]),
        str(r["country"]),
        str(r["admin_level"]),
        str(r["category"]),
        str(r["range_type"]),
        int(r["range"]),
        str(r["population_type"]),
        int(r["population"]),
        float(r["population_share"]),
        int(r["population_interval"]),
        float(r["population_interval_share"]),
    )
    for _, r in df_acc.iterrows()
]
cur.executemany("""
    INSERT INTO stg_district_access
    (district_name, iso, hdx_id, country, admin_level, category, range_type, range_value,
     population_type, population, population_share, population_interval, population_interval_share)
    VALUES (:1, :2, :3, :4, :5, :6, :7, :8, :9, :10, :11, :12, :13)
""", acc_rows)
print(f"Staged STG_DISTRICT_ACCESS: {len(acc_rows)} rows")

# 3. Load health_indicators_rwa.csv (30,350 rows)
df_ind = pd.read_csv(os.path.join(DATA_DIR, "health_indicators_rwa.csv"), low_memory=False)
ind_rows = [
    (
        str(r["GHO (CODE)"]),
        str(r["GHO (DISPLAY)"])[:250],
        int(r["YEAR (DISPLAY)"]),
        str(r["REGION (CODE)"]),
        str(r["COUNTRY (CODE)"]),
        None if pd.isna(r["DIMENSION (TYPE)"]) else str(r["DIMENSION (TYPE)"])[:60],
        None if pd.isna(r["DIMENSION (CODE)"]) else str(r["DIMENSION (CODE)"])[:120],
        None if pd.isna(r["DIMENSION (NAME)"]) else str(r["DIMENSION (NAME)"])[:200],
        None if pd.isna(r["Numeric"]) else float(r["Numeric"]),
        None if pd.isna(r["Value"]) else str(r["Value"])[:100],
        None if pd.isna(r["Low"]) else float(r["Low"]),
        None if pd.isna(r["High"]) else float(r["High"]),
    )
    for _, r in df_ind.iterrows()
]
cur.executemany("""
    INSERT INTO stg_health_indicators
    (gho_code, gho_display, year_display, region_code, country_code, dimension_type,
     dimension_code, dimension_name, numeric_val, text_val, low_val, high_val)
    VALUES (:1, :2, :3, :4, :5, :6, :7, :8, :9, :10, :11, :12)
""", ind_rows)
print(f"Staged STG_HEALTH_INDICATORS: {len(ind_rows)} rows")

conn.commit()
cur.close()
conn.close()
print("ALL 36,881 RAW ROWS STAGED SUCCESSFULLY!")