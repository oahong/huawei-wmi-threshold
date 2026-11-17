#!/bin/bash
# Re-arm Huawei EC charge threshold (CHAM + start/stop) via WMI \SBCM.
# The plain SBTT path (charge_control_thresholds / charge_control_end_threshold)
# only writes BCCL/BCCH and is ignored while CHAM=4 (smart charge), so CHAM must
# be set to 1 through SBCM. The EC forgets this after hibernation / a few
# reboots / hours powered off.
#
# ponytail: fixed 40/70 pair. arg = 0x<stop><start>48<mode>1503
#   0x462848011503 = stop 0x46(70), start 0x28(40), DTTS 0x48, mode 1
#
# Every read of .../call performs an ACPI method evaluation that can block
# indefinitely on some WMI commands (observed with 0x0C02), so each read goes
# through `timeout`. Unguarded, a wedged EC hangs boot: Type=oneshot has
# TimeoutStartSec=infinity.
ARG=0x462848011503
DBG=/sys/kernel/debug/huawei-wmi

[ -w "$DBG/arg" ] || exit 0   # debugfs unavailable / not root: nothing to do

call() { timeout 5 cat "$DBG/call" || true; }

printf '%s' "$ARG" > "$DBG/arg" || exit 0
# Reply is [{4-byte pad},{256-byte reply}]; reply[0] is the EC status and the
# first call usually returns 0x01 (not executed). Match the SECOND buffer only:
# the first buffer is always {0x00,0x00,0x00,0x00} and would match a bare
# {0x00, pattern, exiting before the EC actually ran the command.
for _ in 1 2 3; do
    case "$(call)" in
        *'},{0x00,'*) break ;;
    esac
done

# Verify CHAM is 1 (mode 4 = smart charge = user thresholds ignored).
printf '%s' 0x00001603 > "$DBG/arg" || exit 0
call >/dev/null
case "$(call)" in
    *'},{0x00,0x01,'*) logger -t huawei-threshold "CHAM=1 armed, start=40 stop=70" ;;
    *)                 logger -t huawei-threshold "WARN: CHAM not 1, thresholds ignored" ;;
esac
