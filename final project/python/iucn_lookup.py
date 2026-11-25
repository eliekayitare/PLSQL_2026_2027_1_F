# Saves every 20 answers, so it can be stopped (Ctrl+C) and restarted safely.
import getpass, time, requests, oracledb
from concurrent.futures import ThreadPoolExecutor, as_completed

GBIF = "https://api.gbif.org/v1"
pw = getpass.getpass("WILDLIFE password: ")
conn = oracledb.connect(user="WILDLIFE", password=pw, dsn="localhost:1521/xepdb1")
cur = conn.cursor()
cur.execute("""SELECT species_id, scientific_name FROM species
               WHERE species_id NOT IN (SELECT species_id FROM stg_iucn_lookup)""")
todo = cur.fetchall()
print(len(todo), "species to look up")

def get(url, params=None):
    for attempt in range(2):
        try:
            r = requests.get(url, params=params, timeout=10)
            if r.status_code == 404:
                return None
            if r.status_code == 200:
                return r.json()
        except requests.RequestException:
            pass
        time.sleep(1)
    return "ERROR"

def lookup(row):
    sid, name = row
    m = get(f"{GBIF}/species/match", {"name": name})
    if m == "ERROR":
        return None
    if not m or m.get("matchType") == "NONE" or "usageKey" not in m:
        return (sid, name, "NONE", None, None, None, None)
    c = get(f"{GBIF}/species/{m['usageKey']}/iucnRedListCategory")
    if c == "ERROR":
        return None
    return (sid, name, m.get("matchType"), m.get("confidence"), m["usageKey"],
            c.get("code") if c else None, c.get("category") if c else None)

SQL = """INSERT INTO stg_iucn_lookup
  (species_id, scientific_name, match_type, confidence, usage_key, iucn_code, iucn_category)
  VALUES (:1,:2,:3,:4,:5,:6,:7)"""
batch, failed, saved, seen = [], [], 0, 0

def flush():
    global batch, saved
    if batch:
        cur.executemany(SQL, batch)
        conn.commit()
        saved += len(batch)
        batch = []

pool = ThreadPoolExecutor(max_workers=4)
try:
    futures = {pool.submit(lookup, row): row for row in todo}
    for f in as_completed(futures):
        seen += 1
        res = f.result()
        if res:
            batch.append(res)
        else:
            failed.append(futures[f][1])
        if len(batch) >= 20:
            flush()
        print(f"{seen}/{len(todo)} done, {saved} saved, {len(failed)} failed")
except KeyboardInterrupt:
    print("Stopped by you. Saving what is finished...")
    pool.shutdown(wait=False, cancel_futures=True)
finally:
    flush()
print("finished,", saved, "saved this run.")
if failed:
    print("Failed (run again to retry):", failed)