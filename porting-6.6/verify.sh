#!/usr/bin/env bash
# Verifikasi lengkap devicetree ingres 6.6: compile semua target + terapkan overlay + cek konsistensi
set -u
P=/home/claude/k66/port; Q=/home/claude/k66/dt66/qcom; O=/tmp/dtout
rm -rf $O; mkdir -p $O
cd $Q
SUB=$(ls audio/waipio-audio*.dts camera/waipio-camera*.dts mmrm/waipio*mmrm*.dts video/waipio-vidc.dts graphics/gpu/waipio*gpu.dts 2>/dev/null)
$P/dtbuild.sh waipio.dts waipio-v2.dts waipiop.dts waipiop-v2.dts ingres-sm8450-overlay.dts $SUB > $O/build.txt 2>&1
echo "compile: $(grep -c '^\[OK\]' $O/build.txt) OK, $(grep -c 'GAGAL' $O/build.txt) gagal"; grep GAGAL -A3 $O/build.txt
cd $O
for b in waipio waipio-v2 waipiop waipiop-v2; do
  if fdtoverlay -i $b.dtb -o $b-ingres.dtb ingres-sm8450-overlay.dtbo 2>/dev/null; then
    dtc -I dtb -O dts -o $b-ingres.dts $b-ingres.dtb 2>/dev/null
    echo "$b + overlay ingres: OK, cek sel/nama: $(python3 -I $P/checkcells.py $b-ingres.dts | tail -1)"
  else echo "$b + overlay ingres: GAGAL"; fi
done
grep -h 'model = ' waipio-v2-ingres.dts | head -1
