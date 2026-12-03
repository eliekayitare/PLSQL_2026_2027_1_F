"""Automated verification tests for the raw WPdx Rwanda dataset."""

from pathlib import Path
import sys

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.loader.verify_dataset import verify_dataset


def test_wpdx_dataset_checksum_and_count() -> None:
    """Dataset matches CHECKSUMS.txt and has the verified 6,114 Rwanda water points."""
    summary = verify_dataset()
    assert summary["file_name"] == "wpdx_enhanced.csv"
    assert summary["sha256"] == "c9539def678d8641dcc0cfac3bc6d3762f5a9e6584e953ac091cc389a3bcf959"
    assert summary["hxl_tag_row_present"] is True
    assert summary["raw_non_header_lines"] == 6115
    assert summary["verified_water_point_rows"] == 6114
    assert -2.9 <= summary["lat_min"] <= summary["lat_max"] <= -1.0
    assert 28.8 <= summary["lon_min"] <= summary["lon_max"] <= 30.9
