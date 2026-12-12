# =====================================================================
# ARMS website - start
# ---------------------------------------------------------------------
# Asks for the two database passwords (they are kept only in this
# PowerShell process, never written to a file) and starts the website
# at http://localhost:8501
#
#   .\run_website.ps1                       # owner ARMS on localhost:1521/XEPDB1
#   .\run_website.ps1 -User arms -Connect "localhost:1521/XEPDB1"
#
# For "Ask the AI", put your Claude API key in website\.env as one line:
#   ANTHROPIC_API_KEY=your-key        (the file is never committed)
# =====================================================================
param(
    [string]$User = "ARMS",
    [string]$Connect = "localhost:1521/XEPDB1",
    [int]$Port = 8501
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Test-Path ".\.venv\Scripts\python.exe")) {
    Write-Host "Run .\setup_website.ps1 first." -ForegroundColor Red
    exit 1
}

function Read-Secret([string]$prompt) {
    $secure = Read-Host $prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

$env:ARMS_DSN      = $Connect
$env:ARMS_APP_USER = $User
$env:ARMS_SCHEMA   = $User.ToUpper()
if (-not $env:ARMS_APP_PASSWORD) { $env:ARMS_APP_PASSWORD = Read-Secret "Password for $User" }
if (-not $env:ARMS_AI_PASSWORD)  { $env:ARMS_AI_PASSWORD  = Read-Secret "Password for AI_READER" }
if (-not $env:ANTHROPIC_API_KEY -and -not (Test-Path ".\.env")) {
    Write-Host "Note: for 'Ask the AI', create website\.env with the line ANTHROPIC_API_KEY=your-key" -ForegroundColor Yellow
}

& .\.venv\Scripts\python.exe -m streamlit run app.py --server.port $Port `
    --server.headless true --browser.gatherUsageStats false
