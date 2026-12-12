@echo off
rem ARMS website - one-time setup: creates .venv and installs requirements.txt
cd /d "%~dp0"
set "PY="
py -3 -c "import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)" >nul 2>&1 && set "PY=py -3"
if not defined PY python -c "import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)" >nul 2>&1 && set "PY=python"
if not defined PY for /d %%H in (C:\app\*) do for /d %%P in (%%H\product\*) do for /d %%D in (%%P\dbhome*) do if exist "%%D\python\bin\python.exe" set "PY=%%D\python\bin\python.exe"
if not defined PY (
    echo No Python 3.9 or newer found. Install it from https://www.python.org/downloads/
    pause
    exit /b 1
)
echo Using Python: %PY%
%PY% -m venv .venv || exit /b 1
.venv\Scripts\python.exe -m pip install --upgrade pip
.venv\Scripts\python.exe -m pip install -r requirements.txt || exit /b 1
if not exist .env copy .env.example .env >nul && echo Created website\.env - fill in the passwords.
echo Done. Start the website with start_website.bat
pause
