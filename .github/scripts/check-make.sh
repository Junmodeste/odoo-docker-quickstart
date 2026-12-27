#!/usr/bin/env bash
# Checks the data targets of the Makefile against a running throwaway stack.
# Usage: check-make.sh <database with quickstart_example installed>. MAKE overrides the make command.
# The databases and files it creates (suffix $run) go away with the stack and the runner.
set -euo pipefail
db=$1
make=${MAKE:-make}
run=$(date +%s)
tmp=$(mktemp -d)

fail() { echo "FAIL: $*" >&2; exit 1; }
sql() { docker compose exec -T odoo psql -d "$1" -Atc "$2"; }
exists() { [ "$(sql postgres "SELECT count(*) FROM pg_database WHERE datname = '$1'")" = 1 ]; }
marker() { docker compose exec -T odoo cat "/var/lib/odoo/filestore/$1/zz/marker"; }

# A record and a filestore file that must survive.
sql "$db" "INSERT INTO ir_mail_server (name, smtp_host, smtp_authentication, smtp_encryption, active)
           VALUES ('real$run', 'smtp.example.com', 'login', 'none', true)"
docker compose exec -T odoo sh -c 'mkdir -p "/var/lib/odoo/filestore/$1/zz" && echo "$2" > "/var/lib/odoo/filestore/$1/zz/marker"' _ "$db" "$run"
active="SELECT count(*) FROM ir_mail_server WHERE active AND name = 'real$run'"

echo "== backup"
"$make" backup DB="$db" BACKUP_DIR="$tmp"
zip=$(ls "$tmp/$db"-*.zip)
docker compose exec -T odoo python3 -c 'import io, sys, zipfile
z = zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read()))
assert z.testzip() is None
assert {"dump.sql", "manifest.json", "filestore/zz/marker"} <= set(z.namelist())' < "$zip"
if "$make" backup DB="missing_$run" BACKUP_DIR="$tmp"; then fail "backup of a missing database succeeded"; fi
[ "$(ls "$tmp"/*.zip)" = "$zip" ] || fail "a failed backup produced a .zip file"
