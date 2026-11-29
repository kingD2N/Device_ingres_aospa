#!/usr/bin/env bash
# Cek kernel hasil build ROM di server: versi Linux, teks versi lengkap (seperti di
# Setelan > Tentang ponsel), branch dan commit source, kunci FCC 100 W, dan apakah zip
# ROM memang dari build kernel itu.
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
DEVICE="ingres"
RC=0

ok()   { printf '  %s[OK]%s  %s\n' "$c_ok" "$c_0" "$*"; }
cek()  { printf '  %s[CEK]%s %s\n' "$c_wr" "$c_0" "$*"; RC=1; }
row()  { printf '  %-15s %s\n' "$1" "$2"; }
jam()  { date -r "$1" '+%d/%m %H:%M' 2>/dev/null; }

check_src() {
    local src="${1%/}" p k br sub head12 kc img ver rel ko zip
    p="$src/out/target/product/$DEVICE"
    k="$src/$KPATH"
    echo "${c_in}== $src${c_0}"
    if [ ! -d "$p" ]; then
        cek "Belum ada hasil build ($p)"
        return
    fi

    # Source kernel: branch dari local manifest, versi dari Makefile, commit dari git.
    br=$(sed -n 's#.*path="'"$KPATH"'"[^>]*revision="\([^"]*\)".*#\1#p' "$src"/.repo/local_manifests/*.xml 2>/dev/null | head -n 1)
    sub=$(sed -n 's/^SUBLEVEL = //p' "$k/Makefile" 2>/dev/null)
    head12=$(git -C "$k" rev-parse --short=12 HEAD 2>/dev/null)
    kc=$(git -C "$k" log -1 --format='%cs %s' 2>/dev/null | cut -c1-60)
    row "Source kernel" "${br:-?}  (Linux 5.10.${sub:-?})"
    row "Commit" "${head12:-?}  ${kc}"

    # Kernel di boot.img hasil build (kernel GKI disimpan apa adanya di boot.img).
    img="$p/boot.img"
    if [ ! -f "$img" ]; then
        cek "boot.img tidak ada di $p"
        return
    fi
    ver=$(grep -a -m 1 -o 'Linux version 5\.[0-9]*\.[0-9]*[^[:cntrl:]]*' "$img" | head -n 1)
    row "boot.img" "$(jam "$img")"
    if [ -z "$ver" ]; then
        cek "Teks versi kernel tidak ditemukan di boot.img"
        return
    fi
    echo "  $ver"
    rel=$(echo "$ver" | awk '{print $3}')

    if [ -n "$sub" ] && [ "${rel%%-*}" = "5.10.$sub" ]; then
        ok "Versi Linux ${rel%%-*} sama dengan source"
    else
        cek "Versi Linux ${rel%%-*} beda dengan source (5.10.${sub:-?}): build ulang setelah sync"
    fi
    if [ -n "$head12" ]; then
        case "$rel" in
            *"-g$head12"*) ok "Kernel dibangun dari commit source sekarang ($head12)" ;;
            *-g[0-9a-f]*)  cek "Kernel dibangun dari commit lain (${rel##*-g}), source sekarang $head12: build ulang" ;;
            *)             ok "Commit tidak tercatat di versi kernel (dilewati)" ;;
        esac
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
