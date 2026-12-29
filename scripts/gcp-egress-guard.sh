#!/bin/bash
# GCP Free Tier (e2-micro Standard 200 GiB/month) 195 GiB egress circuit breaker
# Dependencies: vnstat, jq, curl, awk
set -euo pipefail

IFACE="${IFACE:-ens4}"
LIMIT_GIB="${LIMIT_GIB:-195}"
WEBHOOK_URL="${WEBHOOK_URL:-}"
DRY_RUN="${DRY_RUN:-0}"

NOW=$(date '+%Y-%m-%d %H:%M:%S')
TX_BYTES=$(vnstat --json m -i "$IFACE" | jq -r '.interfaces[0].traffic.month[-1].tx // 0')
if ! [[ "$TX_BYTES" =~ ^[0-9]+$ ]]; then
	echo "[$NOW] ERROR: Failed to read numeric TX bytes from vnstat for iface=$IFACE (got: '$TX_BYTES')" >&2
	exit 1
fi
TX_GIB=$(awk -v b="$TX_BYTES" 'BEGIN { printf "%.3f", b / 1073741824 }')

echo "[$NOW] iface=$IFACE monthly_tx=${TX_GIB}GiB limit=${LIMIT_GIB}GiB"

EXCEEDED=$(awk -v tx="$TX_GIB" -v lim="$LIMIT_GIB" 'BEGIN { print (tx >= lim) ? 1 : 0 }')
if [ "$EXCEEDED" -eq 1 ]; then
	echo "[$NOW] ALERT: Monthly egress ${TX_GIB} GiB >= ${LIMIT_GIB} GiB! Triggering circuit breaker..."
	if [ -n "$WEBHOOK_URL" ]; then
		curl -s -m 10 -X POST -H "Content-Type: application/json" \
			-d "{\"event\":\"gcp_egress_limit\",\"iface\":\"$IFACE\",\"tx_gib\":$TX_GIB,\"limit_gib\":$LIMIT_GIB}" \
			"$WEBHOOK_URL" >/dev/null 2>&1 || true
	fi
	if [ "$DRY_RUN" = "1" ]; then
		echo "[$NOW] [DRY_RUN] Would execute poweroff now."
	else
		/sbin/poweroff
	fi
fi
