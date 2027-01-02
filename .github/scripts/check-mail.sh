#!/usr/bin/env bash
# Checks docker-compose.mail.yml on a running throwaway stack: an email sent by Odoo must reach Mailpit.
# Usage: check-mail.sh <database without active mail server> [mailpit port]
set -euo pipefail
subject="quickstart $(date +%s)"
docker compose exec -T odoo odoo shell -d "$1" --no-http --smtp=mailpit --smtp-port=1025 <<EOF
from email.message import EmailMessage
message = EmailMessage()
message['Subject'], message['From'], message['To'] = '$subject', 'a@example.com', 'b@example.com'
message.set_content('test')
env['ir.mail_server'].send_email(message)
EOF
inbox=$(curl -fsS "http://localhost:${2:-8025}/api/v1/messages")
[[ "$inbox" == *"$subject"* ]] || { echo "FAIL: email not in Mailpit" >&2; exit 1; }
# The server itself, not only the shell above, must run with the Mailpit options.
docker compose exec -T odoo sh -c 'tr "\0" " " < /proc/1/cmdline' | grep -q -- '--smtp=mailpit' || { echo "FAIL: Odoo started without Mailpit" >&2; exit 1; }
echo "Mail check passed."
