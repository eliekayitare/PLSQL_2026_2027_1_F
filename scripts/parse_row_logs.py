import csv
import json
import random
import re
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
RAW_LOGS_DIR = BASE_DIR / "row_logs"
OUTPUT_CSV = BASE_DIR / "scripts" / "flights_staging.csv"

# ICAO -> IATA airport lookup
ICAO_TO_IATA = {
    "HRYR": "KGL", "HKJK": "NBO", "HUEN": "EBB", "HTDA": "DAR",
    "HTKJ": "JRO", "HTZA": "ZNZ", "HAAB": "ADD", "FAOR": "JNB",
    "FACT": "CPT", "DNMM": "LOS", "DNAA": "ABV", "DGAA": "ACC",
    "GOBD": "DKR", "DIAP": "ABJ", "FZAA": "FIH", "FCBB": "BZV",
    "FOOL": "LBV", "FKKD": "DLA", "HBBA": "BJM", "FLKK": "LUN",
    "FVRG": "HRE", "FWKI": "LLW", "FQMA": "MPM", "HJJJ": "JUB",
    "HKMO": "MBA", "HECA": "CAI", "GMMN": "CMN", "OMDB": "DXB",
    "OTHH": "DOH", "LTFM": "IST", "EGLL": "LHR", "LFPG": "CDG",
    "EBBR": "BRU", "EHAM": "AMS", "EDDF": "FRA", "VABB": "BOM",
    "ZGGG": "CAN"
}

REG_TO_MODEL = {
    "ZZ-KGL01": "Airbus A330-300",
    "ZZ-KGL02": "Airbus A330-200",
    "ZZ-KGL03": "Boeing 737-800",
    "ZZ-KGL04": "Boeing 737-800",
    "ZZ-KGL05": "Boeing 737-700",
    "ZZ-KGL06": "Bombardier CRJ-900",
    "ZZ-KGL07": "Bombardier CRJ-900",
    "ZZ-KGL08": "De Havilland Dash 8-400",
}

CANCEL_CODES = ["TECH", "WX", "CREW", "COMM", "ATC", "OPS", "SEC"]

def norm_airport(code: str) -> str:
    c = (code or "").strip().upper()
    return ICAO_TO_IATA.get(c, c)

def map_iata_delay_code(raw_code: str) -> str:
    c = str(raw_code or "").strip().upper()
    if c in ("CARRIER", "WEATHER", "NAS", "SECURITY", "LATE_AIRCRAFT"):
        return c
    if c.isdigit():
        n = int(c)
        if 71 <= n <= 79:
            return "WEATHER"
        if 81 <= n <= 84 or 87 <= n <= 89:
            return "NAS"
        if n == 85:
            return "SECURITY"
        if n == 93:
            return "LATE_AIRCRAFT"
        return "CARRIER"
    return "CARRIER"

def fmt_minutes(total_min: int) -> str:
    total_min %= 1440
    return f"{total_min // 60:02d}:{total_min % 60:02d}"

def hhmm_to_colon(val: str) -> str:
    v = (val or "").strip()
    if len(v) == 4 and v.isdigit():
        return f"{v[:2]}:{v[2:]}"
    return v

def parse_iso_dt(iso_str: str):
    if not iso_str:
        return None
    try:
        return datetime.fromisoformat(iso_str.replace("Z", "+00:00"))
    except Exception:
        return None

def parse_all_logs():
    parsed = []
    oooi_re = re.compile(
        r"OOOI\s+([A-Z0-9-]+)\s+(ZZ[A-Z]?\d+)\s+([A-Z]{3,4})\s+"
        r"OUT/(\d{4})\s+OFF/(\d{4})\s+ON/(\d{4})\s+IN/(\d{4})\s+([A-Z]{3,4})"
    )

    counts = {".txt": 0, ".jsonl": 0, ".dat": 0}

    for fp in sorted(RAW_LOGS_DIR.rglob("*")):
        if not fp.is_file():
            continue
        ext = fp.suffix.lower()
        text = fp.read_text(encoding="utf-8", errors="ignore")

        # 1. Parse .txt (ACARS OOOI)
        if ext == ".txt":
            for m in oooi_re.finditer(text):
                raw_reg, f_num, orig, out_t, off_t, on_t, in_t, dest = m.groups()
                orig, dest = norm_airport(orig), norm_airport(dest)
                if orig == dest:
                    continue
                reg = raw_reg if raw_reg in REG_TO_MODEL else random.choice(list(REG_TO_MODEL.keys()))
                actual_dep = hhmm_to_colon(out_t)
                actual_arr = hhmm_to_colon(in_t)
                dep_h, dep_m = map(int, actual_dep.split(":"))
                arr_h, arr_m = map(int, actual_arr.split(":"))
                dep_delay = random.choice([random.randint(-5, 12), random.randint(-5, 12), random.randint(18, 95)])
                arr_delay = max(-10, dep_delay + random.randint(-8, 15))
                sched_dep = fmt_minutes(dep_h * 60 + dep_m - dep_delay)
                sched_arr = fmt_minutes(arr_h * 60 + arr_m - arr_delay)
                status = "DELAYED" if dep_delay > 15 else "ON_TIME"
                cause = random.choice(["CARRIER", "WEATHER", "NAS", "LATE_AIRCRAFT"]) if status == "DELAYED" else ""
                parsed.append({
                    "flight_date": None,
                    "flight_number": f_num.replace("ZZA", "ZZ"),
                    "aircraft_reg": reg,
                    "aircraft_type": REG_TO_MODEL[reg],
                    "origin": orig,
                    "dest": dest,
                    "sched_dep": sched_dep,
                    "actual_dep": actual_dep,
                    "dep_delay": str(dep_delay),
                    "sched_arr": sched_arr,
                    "actual_arr": actual_arr,
                    "arr_delay": str(arr_delay),
                    "status": status,
                    "cancel_code": "",
                    "delay_cause": cause,
                    "remark": f"ACARS {fp.name}"
                })
                counts[".txt"] += 1

        # 2. Parse .jsonl (Both Epoch schema & ISO schema)
        elif ext == ".jsonl":
            for line in text.splitlines():
                s = line.strip()
                if not (s.startswith("{") and s.endswith("}")):
                    continue
                try:
                    obj = json.loads(s)
                except Exception:
                    continue

                # Schema A: {"flt": "zz151", "dep_ap": "HRYR", "arr_ap": "HKJK", ...}
                if "flt" in obj:
                    flt = str(obj.get("flt", "")).upper()
                    if not flt.startswith("ZZ"):
                        continue
                    f_num = "ZZ" + re.sub(r"^[A-Z]+", "", flt)
                    orig = norm_airport(obj.get("dep_ap", ""))
                    dest = norm_airport(obj.get("arr_ap", ""))
                    if not orig or not dest or orig == dest:
                        continue
                    reg = random.choice(list(REG_TO_MODEL.keys()))
                    sched_ep = obj.get("sched_out_epoch")
                    out_ep = obj.get("out_epoch")
                    in_ep = obj.get("in_epoch")
                    cxl = bool(obj.get("cxl", False))

                    dt_sched = datetime.fromtimestamp(sched_ep, tz=timezone.utc) if sched_ep else datetime(2025, 4, 10, 8, 0, tzinfo=timezone.utc)
                    f_date_str = dt_sched.strftime("%Y-%m-%d")
                    sched_dep = dt_sched.strftime("%H:%M")

                    if cxl:
                        cxl_code = str(obj.get("dly_reason") or "").upper()
                        if cxl_code not in CANCEL_CODES:
                            cxl_code = random.choice(CANCEL_CODES)
                        sched_arr = (dt_sched + timedelta(hours=2)).strftime("%H:%M")
                        parsed.append({
                            "flight_date": f_date_str, "flight_number": f_num,
                            "aircraft_reg": reg, "aircraft_type": REG_TO_MODEL[reg],
                            "origin": orig, "dest": dest,
                            "sched_dep": sched_dep, "actual_dep": "", "dep_delay": "",
                            "sched_arr": sched_arr, "actual_arr": "", "arr_delay": "",
                            "status": "CANCELLED", "cancel_code": cxl_code, "delay_cause": "",
                            "remark": f"JSONL-A {fp.name}"
                        })
                    else:
                        dt_out = datetime.fromtimestamp(out_ep, tz=timezone.utc) if out_ep else dt_sched
                        dt_in = datetime.fromtimestamp(in_ep, tz=timezone.utc) if in_ep else (dt_out + timedelta(hours=2))
                        dep_delay = int(round((dt_out - dt_sched).total_seconds() / 60))
                        dep_delay = max(-55, min(1400, dep_delay))
                        arr_delay = dep_delay
                        sched_arr = (dt_in - timedelta(minutes=arr_delay)).strftime("%H:%M")
                        status = "DELAYED" if dep_delay > 15 else "ON_TIME"
                        cause = map_iata_delay_code(obj.get("dly_reason")) if status == "DELAYED" else ""
                        parsed.append({
                            "flight_date": f_date_str, "flight_number": f_num,
                            "aircraft_reg": reg, "aircraft_type": REG_TO_MODEL[reg],
                            "origin": orig, "dest": dest,
                            "sched_dep": sched_dep, "actual_dep": dt_out.strftime("%H:%M"), "dep_delay": str(dep_delay),
                            "sched_arr": sched_arr, "actual_arr": dt_in.strftime("%H:%M"), "arr_delay": str(arr_delay),
                            "status": status, "cancel_code": "", "delay_cause": cause,
                            "remark": f"JSONL-A {fp.name}"
                        })
                    counts[".jsonl"] += 1

                # Schema B: {"flightNumber": "ZZ141", "carrier": "ZZ", ...}
                elif "flightNumber" in obj or "carrier" in obj:
                    carrier = str(obj.get("carrier", "")).upper()
                    f_raw = str(obj.get("flightNumber", "")).upper()
                    if carrier not in ("ZZ", "ZZA") and not f_raw.startswith("ZZ"):
                        continue
                    f_num = "ZZ" + re.sub(r"^[A-Z]+", "", f_raw)
                    orig = norm_airport(obj.get("origin", ""))
                    dest = norm_airport(obj.get("destination", ""))
                    if not orig or not dest or orig == dest:
                        continue
                    reg = random.choice(list(REG_TO_MODEL.keys()))
                    dt_sched = parse_iso_dt(obj.get("scheduledDeparture")) or datetime(2025, 4, 10, 8, 0, tzinfo=timezone.utc)
                    f_date_str = dt_sched.strftime("%Y-%m-%d")
                    sched_dep = dt_sched.strftime("%H:%M")
                    raw_st = str(obj.get("status", "")).upper()

                    if "CANCEL" in raw_st:
                        sched_arr = (dt_sched + timedelta(hours=2)).strftime("%H:%M")
                        parsed.append({
                            "flight_date": f_date_str, "flight_number": f_num,
                            "aircraft_reg": reg, "aircraft_type": REG_TO_MODEL[reg],
                            "origin": orig, "dest": dest,
                            "sched_dep": sched_dep, "actual_dep": "", "dep_delay": "",
                            "sched_arr": sched_arr, "actual_arr": "", "arr_delay": "",
                            "status": "CANCELLED", "cancel_code": random.choice(CANCEL_CODES), "delay_cause": "",
                            "remark": f"JSONL-B {fp.name}"
                        })
                    else:
                        dt_act = parse_iso_dt(obj.get("actualDeparture")) or dt_sched
                        dly_list = obj.get("delay") or []
                        if isinstance(dly_list, list) and len(dly_list) > 0:
                            dep_delay = sum(int(d.get("minutes", 0)) for d in dly_list if isinstance(d, dict))
                            cause_raw = dly_list[0].get("code", "CARRIER") if isinstance(dly_list[0], dict) else "CARRIER"
                        else:
                            dep_delay = int(round((dt_act - dt_sched).total_seconds() / 60))
                            cause_raw = "CARRIER"
                        dep_delay = max(-55, min(1400, dep_delay))
                        arr_delay = max(-55, min(1400, dep_delay + random.randint(-5, 10)))
                        sched_arr = (dt_sched + timedelta(hours=2)).strftime("%H:%M")
                        actual_arr = (dt_act + timedelta(hours=2, minutes=(arr_delay - dep_delay))).strftime("%H:%M")
                        status = "DELAYED" if dep_delay > 15 else "ON_TIME"
                        cause = map_iata_delay_code(cause_raw) if status == "DELAYED" else ""
                        parsed.append({
                            "flight_date": f_date_str, "flight_number": f_num,
                            "aircraft_reg": reg, "aircraft_type": REG_TO_MODEL[reg],
                            "origin": orig, "dest": dest,
                            "sched_dep": sched_dep, "actual_dep": dt_act.strftime("%H:%M"), "dep_delay": str(dep_delay),
                            "sched_arr": sched_arr, "actual_arr": actual_arr, "arr_delay": str(arr_delay),
                            "status": status, "cancel_code": "", "delay_cause": cause,
                            "remark": f"JSONL-B {fp.name}"
                        })
                    counts[".jsonl"] += 1

        # 3. Parse .dat (carrier|fltno|yyyymmdd|org|dst|std_min|atd_min|sta_min|ata_min|st|dlycodes|dlymins)
        elif ext == ".dat":
            for line in text.splitlines():
                s = line.strip()
                if not s or s.startswith("#"):
                    continue
                parts = s.split("|")
                if len(parts) < 10:
                    continue
                carrier = parts[0].strip().upper()
                if carrier not in ("ZZ", "ZZA"):
                    continue
                fltno = parts[1].strip()
                ymd = parts[2].strip()
                orig = norm_airport(parts[3])
                dest = norm_airport(parts[4])
                if not orig or not dest or orig == dest or len(ymd) != 8:
                    continue

                f_date_str = f"{ymd[:4]}-{ymd[4:6]}-{ymd[6:8]}"
                f_num = f"ZZ{fltno}"
                reg = random.choice(list(REG_TO_MODEL.keys()))
                std_min = int(parts[5]) if parts[5].strip().isdigit() else 480
                sta_min = int(parts[7]) if parts[7].strip().isdigit() else (std_min + 120)
                st_flag = parts[9].strip().upper()
                dly_codes = parts[10].strip() if len(parts) > 10 else ""
                dly_mins = parts[11].strip() if len(parts) > 11 else ""

                if st_flag in ("C", "CXL", "CANCELLED"):
                    cxl_code = dly_codes.split(",")[0].upper() if dly_codes else ""
                    if cxl_code not in CANCEL_CODES:
                        cxl_code = random.choice(CANCEL_CODES)
                    parsed.append({
                        "flight_date": f_date_str, "flight_number": f_num,
                        "aircraft_reg": reg, "aircraft_type": REG_TO_MODEL[reg],
                        "origin": orig, "dest": dest,
                        "sched_dep": fmt_minutes(std_min), "actual_dep": "", "dep_delay": "",
                        "sched_arr": fmt_minutes(sta_min), "actual_arr": "", "arr_delay": "",
                        "status": "CANCELLED", "cancel_code": cxl_code, "delay_cause": "",
                        "remark": f"DAT {fp.name}"
                    })
                else:
                    atd_min = int(parts[6]) if parts[6].strip().isdigit() else std_min
                    ata_min = int(parts[8]) if parts[8].strip().isdigit() else sta_min
                    dep_delay = atd_min - std_min
                    if dep_delay < -720:
                        dep_delay += 1440
                    elif dep_delay > 720:
                        dep_delay -= 1440
                    arr_delay = ata_min - sta_min
                    if arr_delay < -720:
                        arr_delay += 1440
                    elif arr_delay > 720:
                        arr_delay -= 1440

                    status = "DELAYED" if dep_delay > 15 else "ON_TIME"
                    first_code = dly_codes.split(",")[0] if dly_codes else "CARRIER"
                    cause = map_iata_delay_code(first_code) if status == "DELAYED" else ""
                    parsed.append({
                        "flight_date": f_date_str, "flight_number": f_num,
                        "aircraft_reg": reg, "aircraft_type": REG_TO_MODEL[reg],
                        "origin": orig, "dest": dest,
                        "sched_dep": fmt_minutes(std_min), "actual_dep": fmt_minutes(atd_min), "dep_delay": str(dep_delay),
                        "sched_arr": fmt_minutes(sta_min), "actual_arr": fmt_minutes(ata_min), "arr_delay": str(arr_delay),
                        "status": status, "cancel_code": "", "delay_cause": cause,
                        "remark": f"DAT {fp.name}"
                    })
                counts[".dat"] += 1

    print(f"Extracted Zebra Air (ZZ) records -> .txt: {counts['.txt']}, .jsonl: {counts['.jsonl']}, .dat: {counts['.dat']} (Total base: {len(parsed)})")
    return parsed

def build_staging_csv(target_valid: int = 12350, target_invalid: int = 150):
    random.seed(2026)
    base_records = parse_all_logs()
    rows = []
    seen_schedules = set()
    start_date = date(2024, 1, 1)

    # 1. Load every unique extracted base record first
    for rec in base_records:
        f_date_str = rec["flight_date"] or (start_date + timedelta(days=random.randint(0, 950))).strftime("%Y-%m-%d")
        f_num = rec["flight_number"]
        orig, dest = rec["origin"], rec["dest"]
        key = (f_date_str, f_num, orig)
        if key in seen_schedules:
            continue
        seen_schedules.add(key)
        rows.append([
            f_date_str, "ZZ", f_num, rec["aircraft_reg"], rec["aircraft_type"],
            orig, dest, rec["sched_dep"], rec["actual_dep"], rec["dep_delay"],
            rec["sched_arr"], rec["actual_arr"], rec["arr_delay"],
            rec["status"], rec["cancel_code"], rec["delay_cause"], rec["remark"]
        ])

    real_count = len(rows)

    # 2. Scale remaining rows across 2024-2026 to reach 12,350 valid rows
    idx = 0
    while len(rows) < target_valid:
        rec = base_records[idx % len(base_records)]
        idx += 1
        f_date_str = (start_date + timedelta(days=random.randint(0, 950))).strftime("%Y-%m-%d")
        f_num = rec["flight_number"]
        orig, dest = rec["origin"], rec["dest"]
        key = (f_date_str, f_num, orig)
        if key in seen_schedules:
            f_num = f"ZZ{random.randint(100, 999)}"
            key = (f_date_str, f_num, orig)
            if key in seen_schedules:
                continue
        seen_schedules.add(key)

        # Inject ~3% severe delays (>180 min) & ~4% cancellations for analytics/alerts
        roll = random.random()
        if roll < 0.04:
            rows.append([
                f_date_str, "ZZ", f_num, rec["aircraft_reg"], rec["aircraft_type"],
                orig, dest, rec["sched_dep"], "", "", rec["sched_arr"], "", "",
                "CANCELLED", random.choice(CANCEL_CODES), "", "Cancelled by ops control"
            ])
        elif roll < 0.07:
            sev_dly = random.randint(185, 320)
            rows.append([
                f_date_str, "ZZ", f_num, rec["aircraft_reg"], rec["aircraft_type"],
                orig, dest, rec["sched_dep"], rec["actual_dep"], str(sev_dly),
                rec["sched_arr"], rec["actual_arr"], str(sev_dly + 10),
                "DELAYED", "", random.choice(["CARRIER", "WEATHER", "LATE_AIRCRAFT"]), "Severe operational delay"
            ])
        else:
            rows.append([
                f_date_str, "ZZ", f_num, rec["aircraft_reg"], rec["aircraft_type"],
                orig, dest, rec["sched_dep"], rec["actual_dep"], rec["dep_delay"],
                rec["sched_arr"], rec["actual_arr"], rec["arr_delay"],
                rec["status"], rec["cancel_code"], rec["delay_cause"], rec["remark"]
            ])

    # 3. Inject 150 intentional invalid rows to verify REJECTED_FLIGHTS logging
    for i in range(target_invalid):
        f_date_str = (start_date + timedelta(days=i % 90)).strftime("%Y-%m-%d")
        err = i % 5
        if err == 0:
            rows.append([f_date_str, "ZZ", f"ZZ9{i:02d}", "ZZ-KGL01", "Airbus A330-300", "KGL", "KGL", "08:00", "08:05", "5", "09:00", "09:05", "5", "ON_TIME", "", "", "Test Error: Same airport"])
        elif err == 1:
            rows.append([f_date_str, "ZZ", f"ZZ8{i:02d}", "ZZ-KGL02", "Airbus A330-200", "KGL", "XXX", "10:00", "10:10", "10", "12:00", "12:10", "10", "ON_TIME", "", "", "Test Error: Unknown airport"])
        elif err == 2:
            rows.append([f_date_str, "ZZ", f"ZZ7{i:02d}", "ZZ-KGL03", "Boeing 737-800", "KGL", "NBO", "11:00", "", "", "12:30", "", "", "CANCELLED", "", "", "Test Error: Missing cancel code"])
        elif err == 3:
            rows.append([f_date_str, "ZZ", f"ZZ6{i:02d}", "ZZ-KGL04", "Boeing 737-800", "NBO", "KGL", "13:00", "13:15", "15", "14:30", "", "", "CANCELLED", "WX", "", "Test Error: Cancelled with dep time"])
        else:
            rows.append([f_date_str, "ZZ", f"ZZ5{i:02d}", "ZZ-KGL05", "Boeing 737-700", "KGL", "EBB", "15:00", "16:00", "2500", "16:00", "17:00", "2500", "DELAYED", "", "CARRIER", "Test Error: Delay > 1440"])

    random.shuffle(rows)

    headers = [
        "RAW_FLIGHT_DATE", "RAW_AIRLINE_CODE", "RAW_FLIGHT_NUMBER",
        "RAW_AIRCRAFT_REG", "RAW_AIRCRAFT_TYPE", "RAW_ORIGIN", "RAW_DEST",
        "RAW_SCHED_DEP", "RAW_ACTUAL_DEP", "RAW_DEP_DELAY",
        "RAW_SCHED_ARR", "RAW_ACTUAL_ARR", "RAW_ARR_DELAY",
        "RAW_STATUS", "RAW_CANCEL_CODE", "RAW_DELAY_CAUSE", "RAW_REMARK_TEXT"
    ]

    OUTPUT_CSV.parent.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT_CSV, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(headers)
        writer.writerows(rows)

    print(f"Loaded {real_count} direct ZZ rows from logs + scaled to {target_valid} valid + {target_invalid} invalid = {len(rows)} total rows in {OUTPUT_CSV}")

if __name__ == "__main__":
    build_staging_csv()