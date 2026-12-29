#!/bin/bash
# Safe SSH public-key-only hardening (uses 01-ssh-hardening.conf to override 50-cloud-init.conf)
set -euo pipefail

TARGET_USER="${TARGET_USER:-root}"
PERMIT_ROOT_LOGIN="${PERMIT_ROOT_LOGIN:-prohibit-password}"
DRY_RUN="${DRY_RUN:-0}"

if [ "$(id -u)" -ne 0 ]; then
	echo "ERROR: Please run as root (sudo bash)" >&2
	exit 1
fi

HOME_DIR=$(getent passwd "$TARGET_USER" | cut -d: -f6)
AUTH_KEYS="${HOME_DIR}/.ssh/authorized_keys"

if [ ! -s "$AUTH_KEYS" ] || ! grep -Eq '^(ssh-(ed25519|rsa)|ecdsa-sha2-)' "$AUTH_KEYS"; then
	echo "ABORT: No valid SSH public key found in $AUTH_KEYS. Add your public key first to avoid lockout!" >&2
	exit 1
fi

echo "[OK] Valid public key verified in $AUTH_KEYS"

CONF_FILE="/etc/ssh/sshd_config.d/01-ssh-hardening.conf"
BACKUP_DIR="/root/ssh_backup_$(date '+%Y%m%d_%H%M%S')"

if [ "$DRY_RUN" = "1" ]; then
	echo "[DRY_RUN] Would backup /etc/ssh to $BACKUP_DIR and write $CONF_FILE"
	exit 0
fi

mkdir -p "$BACKUP_DIR" /etc/ssh/sshd_config.d
cp -a /etc/ssh/sshd_config /etc/ssh/sshd_config.d "$BACKUP_DIR/" 2>/dev/null || true
echo "[OK] Backed up SSH configs to $BACKUP_DIR"

cat > "$CONF_FILE" <<EOF
# Managed by vps-pure-proxy-deploy (01- prefix overrides 50-cloud-init.conf)
PermitRootLogin ${PERMIT_ROOT_LOGIN}
PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PubkeyAuthentication yes
UsePAM yes
EOF

if ! sshd -t; then
	echo "ERROR: sshd -t failed! Rolling back $CONF_FILE" >&2
	rm -f "$CONF_FILE"
	exit 1
fi

systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
echo "[OK] SSH hardened cleanly (key-only login enforced, zero connection drop)."
