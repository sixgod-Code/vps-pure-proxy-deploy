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

echo "[TEST 4] gcp-egress-guard.sh circuit breaker DRY_RUN tests (below & above 195 GiB)..."
MOCK_BIN="${TMP_DIR}/bin"
mkdir -p "$MOCK_BIN"
cat > "${MOCK_BIN}/vnstat" <<'EOF'
#!/bin/sh
printf '{"interfaces":[{"name":"ens4","traffic":{"month":[{"tx":%s}]}}]}\n' "${MOCK_TX_BYTES:-0}"
EOF
chmod +x "${MOCK_BIN}/vnstat"

# Below threshold (50 GiB): must NOT trigger alert
out_low=$(PATH="${MOCK_BIN}:${PATH}" MOCK_TX_BYTES=53687091200 DRY_RUN=1 bash "${REPO_ROOT}/scripts/gcp-egress-guard.sh")
! printf '%s' "$out_low" | grep -Fq "ALERT:"

# Above threshold (196 GiB): MUST trigger alert & DRY_RUN poweroff
out_high=$(PATH="${MOCK_BIN}:${PATH}" MOCK_TX_BYTES=210453397504 DRY_RUN=1 bash "${REPO_ROOT}/scripts/gcp-egress-guard.sh")
printf '%s' "$out_high" | grep -Fq "ALERT:"
printf '%s' "$out_high" | grep -Fq "Would execute poweroff now"
echo "  PASS"

echo "ALL TESTS PASSED!"
