# =====================================================================
# ARMS website - one-time setup
# ---------------------------------------------------------------------
# Creates website\.venv and installs the packages in requirements.txt.
# Uses the first Python 3.9+ it finds: the "py" launcher, "python" on
# the PATH, or the Python that comes with Oracle Database.
#
#   cd website
#   .\setup_website.ps1
# =====================================================================
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Test-Python([string]$exe, [string[]]$pre = @()) {
    try {
        $v = & $exe @pre -c "import sys; print('%d.%d' % sys.version_info[:2])" 2>$null
        if ($LASTEXITCODE -eq 0 -and $v -and [version]$v -ge [version]"3.9") { return $true }
    } catch {}
    return $false
}

$python = $null; $pre = @()
if ((Get-Command py -ErrorAction SilentlyContinue) -and (Test-Python "py" @("-3"))) {
    $python = "py"; $pre = @("-3")
} elseif ((Get-Command python -ErrorAction SilentlyContinue) -and (Test-Python "python")) {
    $python = "python"
} else {
    $oracle = Get-ChildItem "C:\app\*\product\*\dbhome*\python\bin\python.exe" -ErrorAction SilentlyContinue |
              Select-Object -First 1
    if ($oracle -and (Test-Python $oracle.FullName)) { $python = $oracle.FullName }
}
if (-not $python) {
    Write-Host "No Python 3.9 or newer found. Install it from https://www.python.org/downloads/" -ForegroundColor Red
    Write-Host "(tick 'Add python.exe to PATH'), then run this script again."
    exit 1
}

Write-Host "Using Python: $python $pre"
& $python @pre -m venv .venv
& .\.venv\Scripts\python.exe -m pip install --upgrade pip
& .\.venv\Scripts\python.exe -m pip install -r requirements.txt
Write-Host "Done. Start the website with .\run_website.ps1" -ForegroundColor Green
