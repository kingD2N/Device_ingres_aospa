#!/usr/bin/env bash
# Uji compile devicetree ingres 6.6 (cpp + dtc + fdtoverlay), seperti build kernel.
# dtbuild.sh <file.dts|dtbo> ...   (relatif ke dt66/qcom). Hasil di /tmp/dtout
set -u
K=/home/claude/k66
Q=${Q:-$K/dt66/qcom}
KER=$K/kernel
M=$K/qmods/qcom/opensource
OUTD=/tmp/dtout; mkdir -p "$OUTD"
INC=(-I "$Q" -I "$Q/audio" -I "$Q/camera" -I "$Q/display" -I "$Q/display/display"
     -I "$KER/include" -I "$KER/arch/arm64/boot/dts" -I "$KER/scripts/dtc/include-prefixes"
     -I "$M/audio-kernel/include" -I "$M/camera-kernel" -I "$M/synx-kernel" -I "$K/dt66/bindings")
rc=0
for f in "$@"; do
    name=$(basename "${f%.dts}")
    ext=dtb; grep -q '/plugin/' "$Q/$f" && ext=dtbo
    pre="$OUTD/$name.pre.dts"
    if ! cpp -nostdinc -undef -D__DTS__ -x assembler-with-cpp "${INC[@]}" -o "$pre" "$Q/$f" 2> "$OUTD/$name.cpp.log"; then
        echo "[CPP GAGAL] $f"; head -5 "$OUTD/$name.cpp.log"; rc=1; continue
    fi
    if dtc -@ -q -I dts -O dtb -o "$OUTD/$name.$ext" "$pre" 2> "$OUTD/$name.dtc.log"; then
        echo "[OK] $f -> $name.$ext ($(stat -c %s "$OUTD/$name.$ext") byte)"
    else
        echo "[DTC GAGAL] $f"; grep -iE 'error|FATAL' "$OUTD/$name.dtc.log" | head -8; rc=1
    fi
done
exit $rc
