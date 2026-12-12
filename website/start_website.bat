@echo off
rem ARMS website - start at http://localhost:8501 (settings come from website\.env)
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
    echo Run setup_website.bat first.
    pause
    exit /b 1
)
if not exist .env (
    echo Copy .env.example to .env and fill in the passwords first.
    pause
    exit /b 1
)
echo Opening http://localhost:8501 - close this window to stop the website.
start "" http://localhost:8501
.venv\Scripts\python.exe -m streamlit run app.py --server.port 8501 --server.headless true
