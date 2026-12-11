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

TMP_ENV="$(mktemp)"
tr -d '\r' < "$ENV_FILE" > "$TMP_ENV"
set -a
# shellcheck disable=SC1090
. "$TMP_ENV"
set +a
rm -f "$TMP_ENV"

SQL_SCRIPT="$SCRIPT_DIR/reset_demo.sql"
if command -v cygpath >/dev/null 2>&1; then
  SQL_SCRIPT="$(cygpath -w "$SQL_SCRIPT")"
fi

OWNER_PWD="${AQUATRACK_OWNER_PASSWORD:-}"
DEMO_PWD="${AQUATRACK_DEMO_PASSWORD:-${AQUATRACK_GRADER_PASSWORD:-}}"
DSN="${ORACLE_DSN:-localhost:1521/FREEPDB1}"

if [ -z "$OWNER_PWD" ] || [ -z "$DEMO_PWD" ]; then
  echo "Set AQUATRACK_OWNER_PASSWORD and AQUATRACK_DEMO_PASSWORD (or AQUATRACK_GRADER_PASSWORD) in $ENV_FILE." >&2
  exit 1
fi

MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' sqlplus -L -S /nolog <<EOF
SET TERMOUT OFF
SET ECHO OFF
SET VERIFY OFF
CONNECT aquatrack/"$OWNER_PWD"@"$DSN"
SET TERMOUT ON
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE
DEFINE demo_password = '$DEMO_PWD'
@"$SQL_SCRIPT"
EXIT;
EOF
