# Loads the 5 OULAD CSV files into the STG_ staging tables with SQL*Loader.
# Run AFTER sql\07_dataset_tables.sql and sql\08_pkg_load.sql, BEFORE sql\09_run_load.sql.
#
# Usage (from PowerShell):
#   .\load_staging.ps1 -User arms
#   .\load_staging.ps1 -User arms -Connect "localhost:1521/XEPDB1"
# You are asked for the password once. Each run empties the staging tables first.

param(
    [Parameter(Mandatory = $true)][string]$User,
    [string]$Connect = "localhost:1521/XEPDB1",
    [string]$Password
)

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$logs = Join-Path $here "logs"
New-Item -ItemType Directory -Force -Path $logs | Out-Null

if (-not $Password) {
    $secure   = Read-Host "Password for $User" -AsSecureString
    $Password = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
                    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}

$files = @(
    @{ Name = "courses";             Table = "STG_COURSES" },
    @{ Name = "assessments";         Table = "STG_ASSESSMENTS" },
    @{ Name = "studentInfo";         Table = "STG_STUDENT_INFO" },
    @{ Name = "studentRegistration"; Table = "STG_REGISTRATION" },
    @{ Name = "studentAssessment";   Table = "STG_STUDENT_ASSESSMENT" }
)

$failed = $false
foreach ($f in $files) {
    $ctl = Join-Path $here "ctl\$($f.Name).ctl"
    $csv = Join-Path $here "oulad\$($f.Name).csv"
    $log = Join-Path $logs "$($f.Name).log"
    $bad = Join-Path $logs "$($f.Name).bad"

    & sqlldr "userid=$User/`"$Password`"@$Connect" "control=$ctl" "data=$csv" "log=$log" "bad=$bad" "silent=(header,feedback)"
    $code = $LASTEXITCODE

    $loaded = (Select-String -Path $log -Pattern "Rows successfully loaded" | Select-Object -First 1).Line
    if ($code -eq 0) {
        Write-Host ("OK    {0,-24} {1}" -f $f.Table, $loaded.Trim())
    } else {
        Write-Host ("ERROR {0,-24} sqlldr exit code {1}, see {2}" -f $f.Table, $code, $log) -ForegroundColor Red
        $failed = $true
    }
}

if ($failed) { exit 1 }
Write-Host "Staging tables loaded. Next, in SQL Developer: sql\09_run_load.sql"
