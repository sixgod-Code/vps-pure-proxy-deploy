#!/bin/sh
# Disable dun's untested public Cloudflare preferred IPs (wetest + built-in domains)
# while strictly preserving the original subscription token and base CF-WS backend.
# Safe: creates timestamped .bak backup before editing and verifies JSON validity.

set -eu

STATE_FILE="${DUN_STATE_FILE:-/etc/dun/state.json}"
DRY_RUN="${DRY_RUN:-0}"

if [ ! -f "$STATE_FILE" ]; then
	echo "ERROR: dun state file not found: $STATE_FILE" >&2
	exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
	echo "ERROR: python3 is required to safely patch $STATE_FILE" >&2
	exit 1
fi

BAK_FILE="${STATE_FILE}.bak.$(date '+%Y%m%d_%H%M%S')"

if [ "$DRY_RUN" = "1" ]; then
	echo "[DRY_RUN] Would backup $STATE_FILE -> $BAK_FILE"
	echo "[DRY_RUN] Would set cfip = {\"no_wetest\": true, \"no_domains\": true} while preserving token"
	exit 0
fi

cp -a "$STATE_FILE" "$BAK_FILE"
echo "[OK] Backed up state file to: $BAK_FILE"

python3 - "$STATE_FILE" <<'PYEOF'
import json, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)

old_token = data.get("token", "")
cfip = data.get("cfip") if isinstance(data.get("cfip"), dict) else {}
cfip["no_wetest"] = True
cfip["no_domains"] = True
data["cfip"] = cfip

tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
    f.write("\n")

import os
os.replace(tmp, path)
assert data.get("token", "") == old_token, "Token mismatch safety check failed"
print(f"[OK] Disabled public preferred IPs cleanly (no_wetest=True, no_domains=True). Token preserved.")
PYEOF

if [ "${SKIP_SYSTEMCTL:-0}" != "1" ] && command -v systemctl >/dev/null 2>&1; then
	systemctl restart dun
	echo "[OK] Restarted dun.service. Your subscription now outputs ONLY pure direct protocols."
fi
