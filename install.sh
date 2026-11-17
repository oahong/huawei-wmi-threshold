#!/bin/bash
# Install Huawei EC charge-threshold persistence: the arming script + the two
# systemd units that re-run it at boot and after resume.
#
# Nothing is hardcoded: the script is found next to this file, install prefix
# and unit dir come from the environment.
#   sudo ./install.sh
#   sudo PREFIX=/opt/huawei ./install.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run as root: sudo $0" >&2; exit 1; }

DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
SRC=$DIR/huawei-charge-threshold.sh
[ -f "$SRC" ] || { echo "missing $SRC (keep install.sh beside it)" >&2; exit 1; }

PREFIX=${PREFIX:-/usr/local}
UNIT_DIR=${UNIT_DIR:-/etc/systemd/system}
BIN=$PREFIX/bin/huawei-charge-threshold.sh

install -Dm755 "$SRC" "$BIN"
echo "script  -> $BIN"

# Units are generated here so ExecStart can point at $BIN instead of a baked-in
# path. The WMI read is wrapped in `timeout 5` inside the script and
# TimeoutStartSec caps the unit: Type=oneshot defaults to infinity, so without
# both a wedged EC would stall boot.
install -d "$UNIT_DIR"
cat > "$UNIT_DIR/huawei-charge-threshold.service" <<EOF
[Unit]
Description=Arm Huawei EC charge threshold (CHAM=1, 40/70)
After=sysinit.target
ConditionPathExists=/sys/kernel/debug/huawei-wmi/arg

[Service]
Type=oneshot
ExecStart=$BIN
TimeoutStartSec=45
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

cat > "$UNIT_DIR/huawei-charge-threshold-sleep.service" <<EOF
[Unit]
Description=Re-arm Huawei EC charge threshold after sleep
After=suspend.target hibernate.target hybrid-sleep.target

[Service]
Type=oneshot
ExecStart=$BIN
TimeoutStartSec=45

[Install]
WantedBy=suspend.target hibernate.target hybrid-sleep.target
EOF

echo "units   -> $UNIT_DIR/huawei-charge-threshold{,-sleep}.service"

systemctl daemon-reload
systemctl enable --now huawei-charge-threshold.service
systemctl enable huawei-charge-threshold-sleep.service

echo
systemctl status huawei-charge-threshold.service --no-pager -l | head -8
echo "--- arming log ---"
journalctl -t huawei-threshold --no-pager -n 3 || true
