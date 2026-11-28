"""
prepare_data.py - copy the NISR Labour Force Survey files into ONE flat folder
that Oracle can read through the directory object LFS_DATA_DIR.

The files are copied AS THEY ARE (no change to the data). All cleaning is done
later in PL/SQL - this script only renames files so every year follows the
same pattern:

    labour_force_2017.csv ... labour_force_2025.csv   (survey microdata)
    metadata_2017.csv     ... metadata_2025.csv       (codebooks)
    readme_2017.txt       ... readme_2025.txt         (survey descriptions)

Usage:
    python tools/prepare_data.py  <folder with the unzipped 2017-2021 and 2022-2025 folders>  <target folder>
Example (Windows):
    python tools\\prepare_data.py  C:\\Users\\corban\\Downloads\\lfs  C:\\lfs_data
"""
import shutil
import sys
from pathlib import Path


def main(source: Path, target: Path) -> None:
    target.mkdir(parents=True, exist_ok=True)
    copied = 0
    for year_dir in sorted(source.rglob("Labour_Force_Survey_*")):
        if not year_dir.is_dir():
            continue
        year = year_dir.name.rsplit("_", 1)[-1]
        pairs = [
            (year_dir / "dataset" / f"labour_force_{year}.csv", target / f"labour_force_{year}.csv"),
            (year_dir / "metadata.csv", target / f"metadata_{year}.csv"),
            (year_dir / "README.txt", target / f"readme_{year}.txt"),
        ]
        for src, dst in pairs:
            if src.exists():
                shutil.copyfile(src, dst)
                copied += 1
                print(f"copied  {src.name:28s} -> {dst}")
            else:
                print(f"MISSING {src}")
    print(f"\n{copied} files copied to {target} (expected 27 = 9 years x 3 files)")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    main(Path(sys.argv[1]), Path(sys.argv[2]))
