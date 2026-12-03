# RwandaHire - Automated raw data import
# Author: Muyango Hirwa Herve
# Student ID: 29276
# Run only on empty staging tables.

$root = Read-Host "Enter full RwandaHire_Datasets folder path"

$loader = $PSScriptRoot
$logs = Join-Path $root "Import_Logs"

New-Item -ItemType Directory -Path $logs -Force | Out-Null

$tables = @(
    "stg_syn_companies",
    "stg_syn_users",
    "stg_syn_profiles",
    "stg_syn_jobs",
    "stg_syn_job_skills",
    "stg_syn_candidate_skills",
    "stg_syn_applications",
    "stg_li_companies",
    "stg_li_jobs",
    "stg_li_industries",
    "stg_li_job_industries",
    "stg_li_skills",
    "stg_li_job_skills",
    "stg_historical_jobs",
    "stg_labour_force_2023",
    "stg_labour_force_2025",
    "stg_occupations",
    "stg_essential_skills",
    "stg_software_skills"
)

$secure = Read-Host "Enter RwandaHire password" -AsSecureString
$password = (New-Object System.Net.NetworkCredential("", $secure)).Password

Push-Location $root

try {
    foreach ($table in $tables) {

        Write-Host "Importing $table" -ForegroundColor Cyan

        & sqlldr.exe `
            "userid=rwandahire/$password@RWANDAHIRE_DB" `
            "control=$loader\$table.ctl" `
            "log=$logs\$table.log" `
            "bad=$logs\$table.bad" `
            "direct=true" `
            "readsize=16777216"

        if ($LASTEXITCODE -ne 0) {
            throw "Import failed: $table"
        }
    }

    Write-Host "ALL RAW DATA IMPORTED SUCCESSFULLY" -ForegroundColor Green
}
finally {
    Pop-Location
    Remove-Variable password, secure -ErrorAction SilentlyContinue
}