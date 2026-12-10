#!/bin/bash
# Starts Docker, the Oracle container and the NCD-CARE dashboard. Usage: ./run.sh
cd "$(dirname "$0")" || exit 1

if ! docker info >/dev/null 2>&1; then
  echo "Starting Docker Desktop..."
  open -a Docker
  until docker info >/dev/null 2>&1; do sleep 3; done
fi

echo "Starting the database..."
docker start oracle-free >/dev/null 2>&1
until docker logs oracle-free 2>&1 | grep -q "DATABASE IS READY TO USE"; do sleep 3; done
echo "Database ready."

source .venv/bin/activate
if [ -z "$NCD_DB_PASSWORD" ]; then
  read -s -p "Database password for ncd_care: " NCD_DB_PASSWORD
  echo
  export NCD_DB_PASSWORD
fi
if [ -z "$NCD_AI_PASSWORD" ]; then
  read -s -p "Password for ai_reader (the assistant's read-only user, press Enter to skip): " NCD_AI_PASSWORD
  echo
  export NCD_AI_PASSWORD
fi
export NCD_DB_DSN="${NCD_DB_DSN:-127.0.0.1:1521/freepdb1}"
streamlit run app.py
