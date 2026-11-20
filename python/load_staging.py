import pandas as pd
import oracledb

# 1. Path to your unzipped Kaggle PaySim CSV
CSV_PATH = "data/PS_20174392719_1491204439457_log.csv"

print("Reading PaySim CSV...")
df = pd.read_csv(CSV_PATH)

# 2. Keep all real fraud rows (8,213) + sample 191,787 normal rows = 200,000 rows total
fraud_df = df[df["isFraud"] == 1]
normal_df = df[df["isFraud"] == 0].sample(n=200000 - len(fraud_df), random_state=42)
subset_df = pd.concat([fraud_df, normal_df]).sort_values("step").reset_index(drop=True)

# Inject 25 intentional dirty rows (duplicates, zero amounts, negative balance, invalid type)
# so our PL/SQL ETL cleaning pipeline demonstrates real quarantine & error logging
dirty_rows = pd.DataFrame([
    {"step": 10, "type": "TRANSFER", "amount": 0.0, "nameOrig": "C1000001", "oldbalanceOrg": 5000, "newbalanceOrig": 5000, "nameDest": "C2000001", "oldbalanceDest": 0, "newbalanceDest": 0, "isFraud": 0, "isFlaggedFraud": 0},
    {"step": 12, "type": "CASH_OUT", "amount": -4500.0, "nameOrig": "C1000002", "oldbalanceOrg": 5000, "newbalanceOrig": 9500, "nameDest": "C2000002", "oldbalanceDest": 0, "newbalanceDest": 0, "isFraud": 0, "isFlaggedFraud": 0},
    {"step": 15, "type": "CRYPTO_SWAP", "amount": 12000.0, "nameOrig": "C1000003", "oldbalanceOrg": 20000, "newbalanceOrig": 8000, "nameDest": "C2000003", "oldbalanceDest": 0, "newbalanceDest": 12000, "isFraud": 0, "isFlaggedFraud": 0},
    {"step": 18, "type": "PAYMENT", "amount": 2500.0, "nameOrig": "C1000004", "oldbalanceOrg": -100, "newbalanceOrig": -2600, "nameDest": "M3000001", "oldbalanceDest": 0, "newbalanceDest": 0, "isFraud": 0, "isFlaggedFraud": 0},
])
# Add 10 exact duplicate rows from the subset
duplicates = subset_df.head(10).copy()
final_df = pd.concat([subset_df, dirty_rows, duplicates], ignore_index=True)

print(f"Prepared {len(final_df):,} rows for STG_PAYSIM_RAW...")

# 3. Connect to Oracle momo_guard schema and bulk insert
conn = oracledb.connect(user="momo_guard", password="Momoguard2026", dsn="localhost:1521/XEPDB1")
cursor = conn.cursor()

cursor.execute("TRUNCATE TABLE stg_paysim_raw")

insert_sql = """
    INSERT INTO stg_paysim_raw (
        step_val, txn_type, amount, name_orig,
        oldbalance_orig, newbalance_orig, name_dest,
        oldbalance_dest, newbalance_dest, is_fraud, is_flagged_fraud
    ) VALUES (:1, :2, :3, :4, :5, :6, :7, :8, :9, :10, :11)
"""

rows = list(final_df[[
    "step", "type", "amount", "nameOrig",
    "oldbalanceOrg", "newbalanceOrig", "nameDest",
    "oldbalanceDest", "newbalanceDest", "isFraud", "isFlaggedFraud"
]].itertuples(index=False, name=None))

batch_size = 10000
for i in range(0, len(rows), batch_size):
    cursor.executemany(insert_sql, rows[i:i + batch_size])
    conn.commit()
    print(f"Loaded {min(i + batch_size, len(rows)):,} / {len(rows):,} rows...")

cursor.close()
conn.close()
print("Done! STG_PAYSIM_RAW is ready for PL/SQL cleaning.")