import pandas as pd

SOURCE = "dataset/results.txt"                 # full 2025 survey (172 columns)
TARGET = "survey_2025_slim.csv"        # small file for the Oracle staging table

KEEP = [
    "ResponseId",                      # survey respondent id
    "Country",                         # country (text)
    "DevType",                         # job role
    "EdLevel",                         # education level
    "WorkExp",                         # years of work experience
    "YearsCode",                       # years coding
    "Employment",                      # employment status
    "Currency",                        # currency the person was paid in
    "ConvertedCompYearly",             # yearly pay already converted to USD
    # skills: each cell holds many values separated by semicolons
    "LanguageHaveWorkedWith",
    "DatabaseHaveWorkedWith",
    "PlatformHaveWorkedWith",          # cloud platforms
    "WebframeHaveWorkedWith",
    "AIModelsHaveWorkedWith",          # AI / ML models
]

# dtype=str keeps every value exactly as in the file (no silent changes)
df = pd.read_csv(SOURCE, usecols=KEEP, dtype=str, encoding="utf-8-sig")
df = df[KEEP]                          # fixed column order
df.to_csv(TARGET, index=False, encoding="utf-8")

print("rows written:", len(df))
print("columns:", len(df.columns))
print(df.isna().sum())                 # how many blanks per column
