#!/usr/bin/env bash
# Cek kernel hasil build ROM di server: versi Linux, teks versi lengkap (seperti di
# Setelan > Tentang ponsel), branch dan commit source, kunci FCC 100 W, mode Flat
# Ingres Parts, dan apakah zip ROM memang dari build kernel itu. Kernel 5.10 maupun
# kernel 6.6 kingD2N (EvoX KERNEL66=1) dikenali dari local manifest source.
#
# Pakai:
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/cek-kernel.sh)
#       semua source ROM di folder home yang punya hasil build
#   bash <(curl -fsSL .../cek-kernel.sh) ~/evox
#       satu folder source saja
#
# Hanya membaca. Tidak mengubah source maupun hasil build.
set -u
cd "$HOME" 2>/dev/null || cd /

c_ok=$'\033[1;32m'; c_wr=$'\033[1;33m'; c_in=$'\033[1;34m'; c_0=$'\033[0m'
KPATH="kernel/xiaomi/sm8450"
K66="kernel/platform/kernel-6.6/vendor/xiaomi"
DEVICE="ingres"
RC=0

ok()   { printf '  %s[OK]%s  %s\n' "$c_ok" "$c_0" "$*"; }
cek()  { printf '  %s[CEK]%s %s\n' "$c_wr" "$c_0" "$*"; RC=1; }
row()  { printf '  %-15s %s\n' "$1" "$2"; }
jam()  { date -r "$1" '+%d/%m %H:%M' 2>/dev/null; }

check_src() {
    local src="${1%/}" p k kp kv br sub head head12 kc mc img ver rel g ko zip
    p="$src/out/target/product/$DEVICE"
    echo "${c_in}== $src${c_0}"
    if [ ! -d "$p" ]; then
        cek "Belum ada hasil build ($p)"
        return
    fi

    # Source kernel: 6.6 kingD2N kalau local manifest memakainya (EvoX KERNEL66=1),
    # selain itu 5.10. Branch dari local manifest, versi dari Makefile, commit dari git.
    if grep -qs "path=\"$K66/sm8450-kernel\"" "$src"/.repo/local_manifests/*.xml; then
        kp="$K66/sm8450-kernel"; kv=6.6
    else
        kp="$KPATH"; kv=5.10
    fi
    k="$src/$kp"
    br=$(sed -n 's#.*path="'"$kp"'"[^>]*revision="\([^"]*\)".*#\1#p' "$src"/.repo/local_manifests/*.xml 2>/dev/null | head -n 1)
    sub=$(sed -n 's/^SUBLEVEL = //p' "$k/Makefile" 2>/dev/null)
    head=$(git -C "$k" rev-parse HEAD 2>/dev/null)
    head12=${head:0:12}
    kc=$(git -C "$k" log -1 --format='%cs %s' 2>/dev/null | cut -c1-60)
    row "Source kernel" "${br:-?}  (Linux $kv.${sub:-?})"
    row "Commit" "${head12:-?}  ${kc}"
    if [ "$kv" = 6.6 ]; then
        mc=$(git -C "$src/$K66/sm8450-modules" log -1 --format='%h %cs %s' 2>/dev/null | cut -c1-60)
        row "Modul vendor" "${mc:-?}"
    fi

    # Kernel di boot.img hasil build (kernel GKI disimpan apa adanya di boot.img).
    img="$p/boot.img"
    if [ ! -f "$img" ]; then
        cek "boot.img tidak ada di $p"
        return
    fi
    ver=$(grep -a -m 1 -o 'Linux version [56]\.[0-9]*\.[0-9]*[^[:cntrl:]]*' "$img" | head -n 1)
    row "boot.img" "$(jam "$img")"
    if [ -z "$ver" ]; then
        cek "Teks versi kernel tidak ditemukan di boot.img"
        return
    fi
    echo "  $ver"
    rel=$(echo "$ver" | awk '{print $3}')

    if [ -n "$sub" ] && [ "${rel%%-*}" = "$kv.$sub" ]; then
        ok "Versi Linux ${rel%%-*} sama dengan source"
    else
        cek "Versi Linux ${rel%%-*} beda dengan source ($kv.${sub:-?}): build ulang setelah sync"
    fi
    if [ -n "$head" ]; then
        g=$(grep -oE -- '-g[0-9a-f]{7,40}' <<<"$rel" | head -n 1)
        g=${g#-g}
        if [ -z "$g" ]; then
            ok "Commit tidak tercatat di versi kernel (dilewati)"
        elif [ "${head#"$g"}" != "$head" ]; then
            ok "Kernel dibangun dari commit source sekarang ($head12)"
        else
            cek "Kernel dibangun dari commit lain ($g), source sekarang $head12: build ulang"
        fi
    fi
    if echo "$ver" | grep -q -e '://' -e '(/'; then
        cek "Teks compiler masih memuat alamat repo / path build"
    else
        ok "Teks compiler ringkas"
    fi

    # Kunci FCC 100 W di modul charger (vendor_dlkm / vendor_ramdisk).
    ko=$(find "$p" -name qti_battery_charger_main.ko -path '*/lib/modules/*' 2>/dev/null | head -n 1)
    if [ -z "$ko" ]; then
        cek "Modul qti_battery_charger_main.ko tidak ditemukan"
    elif grep -a -q 'fcc_cap_ua' "$ko"; then
        ok "Kunci FCC 100 W ada (qti_battery_charger_main.ko)"
    else
        cek "Kunci FCC 100 W tidak ada di qti_battery_charger_main.ko"
    fi

    # Mode Flat Ingres Parts: node disp_param di driver display.
    ko=$(find "$p" -name msm_drm.ko -path '*/lib/modules/*' 2>/dev/null | head -n 1)
    if [ -z "$ko" ]; then
        cek "Modul msm_drm.ko tidak ditemukan"
    elif grep -a -q 'disp_param' "$ko"; then
        ok "Mode Flat ada (disp_param di msm_drm.ko)"
    else
        cek "Mode Flat tidak ada di msm_drm.ko (node disp_param)"
    fi

    # Zip ROM terbaru harus dibuat setelah boot.img (zip berisi boot.img itu).
    zip=$(ls -t "$p"/*.zip 2>/dev/null | grep -v -e target_files -e '-ota-' | head -n 1)
    if [ -z "$zip" ]; then
        cek "Belum ada zip ROM di $p"
    else
        row "Zip terbaru" "$(basename "$zip")  ($(jam "$zip"))"
        if [ "$img" -nt "$zip" ]; then
            cek "boot.img lebih baru dari zip: zip ini dari build sebelumnya"
        else
            ok "Zip memuat kernel di atas"
        fi
    fi
}

if [ $# -ge 1 ]; then
    for s in "$@"; do check_src "$s"; echo; done
else
    found=0
    for r in "$HOME"/*/.repo; do
        [ -d "$r" ] || continue
        s=$(dirname "$r")
        [ -d "$s/out/target/product/$DEVICE" ] || continue
        check_src "$s"; echo
        found=1
    done
    [ "$found" = 1 ] || { echo "Belum ada source ROM dengan hasil build di $HOME"; exit 1; }
fi

if [ "$RC" = 0 ]; then
    echo "${c_ok}Semua cek lolos.${c_0} Di HP, Setelan > Tentang ponsel > Versi kernel harus sama dengan teks di atas."
else
    echo "${c_wr}Ada yang perlu dicek (tanda [CEK]).${c_0}"
fi
exit "$RC"
