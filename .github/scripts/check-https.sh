#!/usr/bin/env bash
# Checks docker-compose.https.yml on a running throwaway stack with DOMAIN=localhost (Caddy signs its own certificate).
# Usage: check-https.sh [https port] [http port]
set -euo pipefail
url="https://localhost:${1:-443}"
fail() { echo "FAIL: $*" >&2; docker compose logs --tail 40 odoo caddy >&2; exit 1; }

for _ in $(seq 1 60); do curl -kfsS "$url/web/health" >/dev/null 2>&1 && break; sleep 2; done
curl -kfsS "$url/web/health" || fail "no answer over HTTPS"
login=$(curl -kfsS "$url/web/login")
[[ "$login" == *'name="login"'* ]] || fail "no login page: is ODOO_DB served?"

code=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${2:-80}/web/login")
[ "$code" = 308 ] || fail "HTTP is not redirected to HTTPS ($code)"
[ -z "$(docker compose ps odoo --format '{{range .Publishers}}{{if .PublishedPort}}{{.PublishedPort}} {{end}}{{end}}')" ] || fail "Odoo is still published without HTTPS"

# With workers, only port 8072 accepts websockets: a 101 proves the Caddy route.
ws=$(curl -ksi --http1.1 --max-time 5 -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
  -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' -H "Origin: $url" "$url/websocket" | head -n 1 || true)
[[ "$ws" == *" 101 "* ]] || fail "websocket refused: $ws"

# The database manager is closed twice: by Caddy, and by Odoo itself.
code=$(curl -ks -w '%{http_code}' "$url/web/database/manager")
[ "$code" = 404 ] || fail "the database manager answers through Caddy"
page=$(docker compose exec -T odoo curl -fsS http://localhost:8069/web/database/manager)
[[ "$page" == *"disabled by the administrator"* ]] || fail "the database manager is open in Odoo"
echo "HTTPS check passed."
