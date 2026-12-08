"""
SokoTrust - load the Olist CSV files into the Oracle STAGING tables.

This script does no validation on purpose: every value is loaded as text
into STG_* tables. Validation, duplicate detection, conversions and
rejection logging are done inside Oracle by IMPORT_PKG (BULK COLLECT /
FORALL), so the database stays the single source of truth.

Usage
  python data/load_staging.py --data-dir data/olist             # load
  python data/load_staging.py --data-dir data/olist --dry-run   # only read & count

Connection (environment variables, defaults shown):
  SOKO_DB_DSN=localhost:1521/FREEPDB1  SOKO_OWNER_USER=sokotrust
  SOKO_OWNER_PASSWORD=SokoTrust#2026

Each file may be either NAME.csv or NAME.csv.zip (as downloaded).
"""
import argparse
import csv
import io
import os
import sys
import time
import zipfile

# file stem -> (staging table, expected CSV columns in order)
FILES = {
    "olist_customers_dataset": ("STG_CUSTOMERS", [
        "customer_id", "customer_unique_id", "customer_zip_code_prefix", "customer_city", "customer_state"]),
    "olist_sellers_dataset": ("STG_SELLERS", [
        "seller_id", "seller_zip_code_prefix", "seller_city", "seller_state"]),
    "olist_products_dataset": ("STG_PRODUCTS", [
        "product_id", "product_category_name", "product_name_lenght", "product_description_lenght",
        "product_photos_qty", "product_weight_g", "product_length_cm", "product_height_cm", "product_width_cm"]),
    "product_category_name_translation": ("STG_CATEGORY_TRANSLATION", [
        "product_category_name", "product_category_name_english"]),
    "olist_orders_dataset": ("STG_ORDERS", [
        "order_id", "customer_id", "order_status", "order_purchase_timestamp", "order_approved_at",
        "order_delivered_carrier_date", "order_delivered_customer_date", "order_estimated_delivery_date"]),
    "olist_order_items_dataset": ("STG_ORDER_ITEMS", [
        "order_id", "order_item_id", "product_id", "seller_id", "shipping_limit_date", "price", "freight_value"]),
    "olist_order_payments_dataset": ("STG_PAYMENTS", [
        "order_id", "payment_sequential", "payment_type", "payment_installments", "payment_value"]),
    "olist_order_reviews_dataset": ("STG_REVIEWS", [
        "review_id", "order_id", "review_score", "review_comment_title", "review_comment_message",
        "review_creation_date", "review_answer_timestamp"]),
}
BATCH = 5000
MAX_LEN = {"review_comment_message": 4000, "review_comment_title": 400}


def open_csv(data_dir, stem):
    """Return a text stream for STEM.csv or STEM.csv.zip, or None if missing."""
    plain = os.path.join(data_dir, stem + ".csv")
    zipped = plain + ".zip"
    if os.path.exists(plain):
        return open(plain, newline="", encoding="utf-8")
    if os.path.exists(zipped):
        zf = zipfile.ZipFile(zipped)
        name = next(n for n in zf.namelist() if n.endswith(".csv"))
        return io.TextIOWrapper(zf.open(name), encoding="utf-8", newline="")
    return None


def read_rows(stream, columns):
    reader = csv.DictReader(stream)          # csv handles quoted multi-line review comments
    missing = [c for c in columns if c not in reader.fieldnames]
    if missing:
        raise ValueError(f"CSV is missing columns {missing}; found {reader.fieldnames}")
    for rec in reader:
        row = []
        for c in columns:
            v = rec.get(c)
            v = None if v is None or v.strip() == "" else v
            if v is not None and c in MAX_LEN:
                v = v[: MAX_LEN[c]]
            row.append(v)
        yield row


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data-dir", default=os.path.join(os.path.dirname(__file__), "olist"))
    ap.add_argument("--dry-run", action="store_true", help="read and count rows without connecting to Oracle")
    args = ap.parse_args()

    conn = cur = None
    if not args.dry_run:
        import oracledb  # pip install oracledb
        conn = oracledb.connect(user=os.getenv("SOKO_OWNER_USER", "sokotrust"),
                                password=os.getenv("SOKO_OWNER_PASSWORD", "SokoTrust#2026"),
                                dsn=os.getenv("SOKO_DB_DSN", "localhost:1521/FREEPDB1"))
        cur = conn.cursor()

    total = 0
    print(f"{'file':40} {'table':26} {'rows':>9} {'sec':>7}")
    for stem, (table, cols) in FILES.items():
        stream = open_csv(args.data_dir, stem)
        if stream is None:
            print(f"{stem:40} {table:26} {'MISSING':>9}  -> download it from Kaggle into {args.data_dir}")
            continue
        t0 = time.time()
        n = 0
        sql = f"INSERT INTO {table} ({', '.join(cols)}) VALUES ({', '.join(':' + str(i + 1) for i in range(len(cols)))})"
        if cur:
            cur.execute(f"TRUNCATE TABLE {table}")
        batch = []
        with stream:
            for row in read_rows(stream, cols):
                batch.append(row)
                if len(batch) == BATCH:
                    if cur:
                        cur.executemany(sql, batch)
                    n += len(batch)
                    batch = []
            if batch:
                if cur:
                    cur.executemany(sql, batch)
                n += len(batch)
        if conn:
            conn.commit()
        total += n
        print(f"{stem:40} {table:26} {n:>9,} {time.time() - t0:>7.1f}")
    print(f"{'TOTAL':40} {'':26} {total:>9,}")
    if conn:
        conn.close()
        print("Staging loaded. Next: run database/50_run_import.sql as SOKOTRUST.")


if __name__ == "__main__":
    sys.exit(main())
