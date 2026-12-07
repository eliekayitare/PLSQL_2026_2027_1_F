"""Download the genuine HDX WPdx Rwanda extract and record its SHA-256 checksum."""

from __future__ import annotations

import hashlib
from pathlib import Path
import urllib.request


HDX_WPDX_RWA_URL = (
    "https://data.humdata.org/dataset/be496f2a-db8e-44eb-bd96-851e69771c63/"
    "resource/d32e3e02-0997-4dae-804e-d8e4144d151c/download/wpdx_enhanced.csv"
)
RAW_DIR = Path(__file__).resolve().parents[2] / "data" / "raw"
TARGET_CSV = RAW_DIR / "wpdx_enhanced.csv"
CHECKSUMS_FILE = RAW_DIR / "CHECKSUMS.txt"


def download_wpdx_rwa(force: bool = False) -> Path:
    """Download wpdx_enhanced.csv from HDX into data/raw/ and update CHECKSUMS.txt."""
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    if TARGET_CSV.exists() and not force:
        digest = hashlib.sha256(TARGET_CSV.read_bytes()).hexdigest()
        CHECKSUMS_FILE.write_text(f"{digest} *wpdx_enhanced.csv\n", encoding="utf-8")
        return TARGET_CSV

    req = urllib.request.Request(HDX_WPDX_RWA_URL, headers={"User-Agent": "AquaTrack/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        payload = resp.read()

    TARGET_CSV.write_bytes(payload)
    digest = hashlib.sha256(payload).hexdigest()
    CHECKSUMS_FILE.write_text(f"{digest} *wpdx_enhanced.csv\n", encoding="utf-8")
    return TARGET_CSV


if __name__ == "__main__":
    path = download_wpdx_rwa(force=False)
    print(f"Dataset ready at {path}")
