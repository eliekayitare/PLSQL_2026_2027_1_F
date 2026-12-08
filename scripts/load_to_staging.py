import csv
import os
import oracledb

DB_USER = "lecturer"
DB_PASS = "auca2026"
DB_DSN  = "localhost:1521/XEPDB1"

CSV_PATH = os.path.join("data", "Charging_Data.csv")
ROW_LIMIT = 25000
BATCH_SIZE = 2500

def load_raw_csv_to_oracle():
    if not os.path.exists(CSV_PATH):
        raise FileNotFoundError(f"Dataset not found at {CSV_PATH}. Ensure Charging_Data.csv is inside data/.")

    print(f"Connecting to Oracle ({DB_DSN}) as {DB_USER}...")
    conn = oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)
    cursor = conn.cursor()

    cursor.execute("TRUNCATE TABLE STG_CHARGING_RAW")

    insert_sql = """
        INSERT INTO STG_CHARGING_RAW (
            STG_ID,
            RAW_USER_ID,
            RAW_CHARGING_POST_ID,
            RAW_LOCATION_INFO,
            RAW_DISTRICT_NAME,
            RAW_ORDER_TIME,
            RAW_POWER_KWH,
            RAW_ELEC_COST,
            RAW_SERVICE_CHARGE,
            RAW_TRANS_AMOUNT,
            RAW_ACTUAL_PAYMENT,
            RAW_START_TIME,
            RAW_END_TIME,
            RAW_PAYMENT_TIME,
            RAW_TEMPERATURE,
            RAW_HUMIDITY,
            RAW_PRECIPITATION,
            RAW_END_CAUSE,
            RAW_IS_FULL_CHARGE,
            RAW_IS_USER_STOP,
            RAW_IS_NONSYS_FAULT,
            RAW_IS_SYS_ISSUE,
            RAW_IS_EV_FAULT,
            RAW_IS_CHARGER_FAULT,
            RAW_IS_ABNORMAL,
            LOAD_STATUS
        ) VALUES (
            :1, :2, :3, :4, :5, :6, :7, :8, :9, :10, :11, :12, :13,
            :14, :15, :16, :17, :18, :19, :20, :21, :22, :23, :24, :25, :26
        )
    """

    batch = []
    loaded_count = 0

    with open(CSV_PATH, mode="r", encoding="gb18030", errors="replace") as f:
        reader = csv.reader(f)
        header = next(reader, None)  # Skip header row
        print(f"Detected {len(header)} CSV columns.")

        for idx, row in enumerate(reader, start=1):
            if idx > ROW_LIMIT:
                break
            if len(row) < 24:
                continue

            # Map exact 24 CSV columns positionally (raw strings preserved for PL/SQL ETL cleaning)
            cleaned_cols = [col.strip() if col is not None else None for col in row[:24]]
            record = (idx, *cleaned_cols, "PENDING")
            batch.append(record)

            if len(batch) >= BATCH_SIZE:
                cursor.executemany(insert_sql, batch)
                conn.commit()
                loaded_count += len(batch)
                print(f"Inserted {loaded_count:,} / {ROW_LIMIT:,} raw rows...")
                batch.clear()

        if batch:
            cursor.executemany(insert_sql, batch)
            conn.commit()
            loaded_count += len(batch)

    cursor.close()
    conn.close()
    print(f"SUCCESS: {loaded_count:,} raw rows loaded into STG_CHARGING_RAW.")

if __name__ == "__main__":
    load_raw_csv_to_oracle()
