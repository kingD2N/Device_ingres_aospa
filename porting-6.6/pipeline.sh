#!/usr/bin/env bash
# Bangun ulang dt66 dari nol: port 3-arah -> DSP waipio -> konversi ADC 6.6 -> perbaikan manual -> compile
set -e
P=/home/claude/k66/port
Q=/home/claude/k66/dt66/qcom
python3 -I $P/port_dt.py
mkdir -p $Q/dsp/waipio
python3 -I - <<'EOF'
import re
Q='/home/claude/k66/dt66/qcom'
src=open(f'{Q}/dsp/cape/cape-dsp.dtsi').read()
sids=[0x1021+i for i in range(9)]+[0x102B+i for i in range(4)]
out=re.sub(r"<&apps_smmu (0x[0-9A-Fa-f]+) 0x0420>", lambda m: f"<&apps_smmu {m.group(1)} 0x1420>" if int(m.group(1),16) in sids else m.group(0), src)
open(f'{Q}/dsp/waipio/waipio-dsp.dtsi','w').write("/* Waipio (SM8450): sama dengan cape-dsp.dtsi, kecuali mask SMMU CDSP 0x1420 seperti waipio 5.10. */\n"+out)
EOF
python3 -I $P/adc66.py
# perbaikan manual (patch kecil per masalah), urut nama file
for f in $P/fixes/*.py; do [ -f "$f" ] && python3 -I "$f"; done
echo "=== compile"
$P/dtbuild.sh waipio.dts waipio-v2.dts waipiop.dts waipiop-v2.dts \
    ingres-sm8450-pm8008-overlay.dts audio/ingres-audio-mtp.dts \
    display/display/ingres-sde-display-mtp-overlay.dts camera/ingres-sm8450-camera-sensor.dts ingres-sm8450-overlay.dts
