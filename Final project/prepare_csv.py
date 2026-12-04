import os
import pandas as pd

# Point to pp-2024.csv in your Downloads folder
raw_csv_path = os.path.expanduser("~/Downloads/pp-2024.csv")

cols = [f"c{i}" for i in range(16)]
print("Reading pp-2024.csv (please wait ~10 seconds)...")
df = pd.read_csv(raw_csv_path, names=cols, header=None, dtype=str)

# Filter ONE county (WEST MIDLANDS) -> 18,000 rows
subset = df[df["c13"].str.upper() == "WEST MIDLANDS"].head(18000).copy()

# Append 5 intentional bad rows so REJECTED_ROWS captures every validation rule
bad_rows = pd.DataFrame([
    ["{BAD-ROW-001}", "250000", "2024-03-10 00:00", "", "D", "N", "F", "12", "", "HIGH STREET", "", "BIRMINGHAM", "BIRMINGHAM", "WEST MIDLANDS", "A", "A"],
    ["{BAD-ROW-002}", "-500", "2024-03-11 00:00", "B1 1AA", "S", "N", "F", "14", "", "NEW STREET", "", "BIRMINGHAM", "BIRMINGHAM", "WEST MIDLANDS", "A", "A"],
    ["{BAD-ROW-003}", "195000", "2099-99-99", "B2 4QA", "T", "N", "L", "8", "", "BROAD STREET", "", "BIRMINGHAM", "BIRMINGHAM", "WEST MIDLANDS", "A", "A"],
    ["{BAD-ROW-004}", "310000", "2024-04-01 00:00", "B3 2NP", "Z", "N", "F", "22", "", "CORPORATION ST", "", "BIRMINGHAM", "BIRMINGHAM", "WEST MIDLANDS", "A", "A"],
    subset.iloc[0].tolist()  # Exact duplicate transaction ID
], columns=cols)

final_df = pd.concat([subset, bad_rows], ignore_index=True)
output_path = "west_midlands_sample.csv"
final_df.to_csv(output_path, index=False, header=False)
print(f"Success! Saved {len(final_df)} rows to {output_path}")