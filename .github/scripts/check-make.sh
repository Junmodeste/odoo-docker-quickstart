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
no_zip() { docker compose exec -T odoo sh -c '! ls /tmp/*.zip 2>/dev/null' || fail "$1 left a copy of the database in the container"; }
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

echo "== restore"
restored=qs_restored_$run
"$make" restore FILE="$zip" DB="$restored"
no_zip "restore"
[ "$(sql "$restored" "$active")" = 1 ] || fail "record lost or database neutralized"
[ "$(marker "$restored")" = "$run" ] || fail "filestore not restored"
uuid="SELECT value FROM ir_config_parameter WHERE key = 'database.uuid'"
[ "$(sql "$restored" "$uuid")" = "$(sql "$db" "$uuid")" ] || fail "database.uuid changed"
sql "$restored" "UPDATE ir_mail_server SET name = 'newer' WHERE name = 'real$run'"
if "$make" restore FILE="$zip" DB="$restored"; then fail "restore overwrote an existing database"; fi
no_zip "a refused restore"
[ "$(sql "$restored" "$active")" = 0 ] || fail "refused restore changed the database"
head -c 5000 "$zip" > "$tmp/truncated.zip"
if "$make" restore FILE="$tmp/truncated.zip" DB="qs_truncated_$run"; then fail "a truncated backup was restored"; fi
no_zip "a failed restore"
if exists "qs_truncated_$run"; then fail "a truncated backup left a database behind"; fi

echo "== copy"
copy=qs_copy_$run
"$make" copy DB="$db" TO="$copy"
[ "$(sql "$copy" "SELECT lower(value) FROM ir_config_parameter WHERE key = 'database.is_neutralized'")" = true ] || fail "copy not neutralized"
[ "$(sql "$copy" "$active")" = 0 ] || fail "real mail server still active in the copy"
[ "$(marker "$copy")" = "$run" ] || fail "filestore not copied"
[ "$(sql "$db" "$active")" = 1 ] || fail "source database changed"
if "$make" copy DB="$db" TO="$copy"; then fail "copy overwrote an existing database"; fi

echo "== i18n-export"
"$make" i18n-export MODULE=quickstart_example DB="$db"
pot=addons/quickstart_example/i18n/quickstart_example.pot
grep -q 'module: quickstart_example' "$pot" || fail "no term of the module in the .pot file"
before=$(cksum < "$pot")
if "$make" i18n-export MODULE=quickstart_example DB="missing_$run"; then fail "exported from a missing database"; fi
if exists "missing_$run"; then fail "the missing database was created"; fi
[ "$(cksum < "$pot")" = "$before" ] || fail "a failed export changed the .pot file"

echo "== help"
"$make" help > "$tmp/help.txt"
for target in $(sed -n 's/^\.PHONY: //p' Makefile); do
  grep -q "^$target " "$tmp/help.txt" || fail "make help does not list $target"
done
echo "All checks passed."
