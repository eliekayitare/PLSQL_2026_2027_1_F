#!/usr/bin/env sh
set -eu

# Idempotent AquaTrack demo reset script (safe to run multiple times).
# Reads connection details and passwords from ../.env without hardcoding secrets.

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
ROOT_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"

if [ ! -f "$ENV_FILE" ]; then
  echo "Missing $ENV_FILE. Copy .env.example to .env and configure Oracle credentials first." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

OWNER_PWD="${AQUATRACK_OWNER_PASSWORD:-}"
DEMO_PWD="${AQUATRACK_DEMO_PASSWORD:-${AQUATRACK_GRADER_PASSWORD:-}}"
DSN="${ORACLE_DSN:-localhost:1521/FREEPDB1}"

if [ -z "$OWNER_PWD" ] || [ -z "$DEMO_PWD" ]; then
  echo "Set AQUATRACK_OWNER_PASSWORD and AQUATRACK_DEMO_PASSWORD (or AQUATRACK_GRADER_PASSWORD) in $ENV_FILE." >&2
  exit 1
fi

sqlplus -L -S /nolog <<EOF
SET TERMOUT OFF
SET ECHO OFF
SET VERIFY OFF
CONNECT aquatrack/"$OWNER_PWD"@"$DSN"
SET TERMOUT ON
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE
DEFINE demo_password = '$DEMO_PWD'
@"$SCRIPT_DIR/reset_demo.sql"
EXIT;
EOF
