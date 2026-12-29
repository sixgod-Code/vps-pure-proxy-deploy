#!/bin/sh
# Automated test suite for vps-pure-proxy-deploy
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

echo "[TEST 1] Shell syntax checks..."
sh -n "${REPO_ROOT}/scripts/disable-dun-public-cfip.sh"
bash -n "${REPO_ROOT}/scripts/ssh-pubkey-hardening.sh"
bash -n "${REPO_ROOT}/scripts/gcp-egress-guard.sh"
echo "  PASS"

echo "[TEST 2] disable-dun-public-cfip.sh JSON mutation, token preservation & .bak check..."
MOCK_STATE="${TMP_DIR}/state.json"
cat > "$MOCK_STATE" <<'EOF'
{
  "ip4": "198.51.100.20",
  "token": "demo_keep_this_token_123",
  "ws": {"host": "cdn.example.com", "path": "/demo"},
  "cfip": {}
}
EOF

DUN_STATE_FILE="$MOCK_STATE" SKIP_SYSTEMCTL=1 sh "${REPO_ROOT}/scripts/disable-dun-public-cfip.sh"

# Verify backup exists
ls "${MOCK_STATE}".bak.* >/dev/null 2>&1

# Verify cfip flags set and token strictly preserved
python3 - "$MOCK_STATE" <<'PYEOF'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["token"] == "demo_keep_this_token_123", "Token was unexpectedly altered!"
assert d["cfip"]["no_wetest"] is True
assert d["cfip"]["no_domains"] is True
assert d["ws"]["host"] == "cdn.example.com"
print("  JSON state verified OK")
PYEOF
echo "  PASS"

echo "[TEST 3] OpenClash YAML template validation..."
python3 - "${REPO_ROOT}/templates/openclash-pure-vps-provider.yaml" <<'PYEOF'
import sys, yaml
doc = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
assert "proxy-providers" in doc
p = doc["proxy-providers"]["GCP俄勒冈-直连"]
assert len(p["override"]["proxy-name"]) == 4
print("  YAML template verified OK")
PYEOF
echo "  PASS"

echo "ALL TESTS PASSED!"
