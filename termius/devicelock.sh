#!/system/bin/sh
# DeviceLockController terus berhenti: matikan aplikasinya dengan cara bawaan Android (status "selesai",
# seperti HP yang tidak terikat cicilan), lalu catat berkas aplikasi lain yang rusak.
#
#   sh devicelock.sh          matikan + periksa
#   sh devicelock.sh balik    kembalikan seperti semula
#
# Aplikasinya TIDAK dihapus: kalau hilang, system_server gagal mulai dan HP bootloop.
# Jalankan di terminal MT Manager setelah `su`. Hasil: Download/devicelock.txt
D=${DEVICELOCK_ROOT:-}
F=${DEVICELOCK_HASIL:-/sdcard/Download/devicelock.txt}
P=com.android.devicelockcontroller
S=$D/data/system/device_lock

# Semua pengguna (profil kerja, aplikasi ganda, ruang privasi). Selama ada satu yang belum dimatikan,
# sistem menghidupkannya lagi di pengguna utama.
semua() {
    for u in $(pm list users | cat | sed -n 's/.*UserInfo{\([0-9]*\):.*/\1/p' | sort -rn); do pm "$1" --user "$u" $P 2>&1 | cat; done
}

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi

if [ "$1" = balik ]; then
    rm -f "$S/device_state.xml"
    semua enable
    echo "Dikembalikan. Restart HP."
    exit 0
fi

# Dex utuh: SHA-1 di kepala dex (byte 12-31) sama dengan SHA-1 isinya mulai byte 32.
# Keluaran: ok, RUSAK, atau kosong bila tidak ada dex. Dex 041 (wadah) dilewati.
cek_dex() {
    unzip -p "$1" "$2" > "$T" 2>/dev/null
    [ -s "$T" ] || return
    v=$(head -c 7 "$T" | tail -c 3)
    case "$v" in 03[5-9]|040) ;; *) return ;; esac
    a=$(head -c 32 "$T" | tail -c 20 | od -An -tx1 | tr -d ' \n')
    b=$(tail -c +33 "$T" | sha1sum | cut -c1-40)
    if [ "$a" = "$b" ]; then echo ok; else echo RUSAK; fi
}

T=${DEVICELOCK_TMP:-/data/local/tmp}/devicelock.dex
echo "1/2  Mematikan DeviceLockController..."
{
    echo "######## $(date)"
    getprop ro.build.version.incremental; uname -r
    echo; echo "######## PENGGUNA"; pm list users | cat
    echo; echo "######## MATIKAN"
    if pm path $P | cat | grep -q '^package:'; then
        mkdir -p "$S"
        echo '<?xml version="1.0" encoding="UTF-8" standalone="yes" ?><device_state is_device_finalized="true" />' > "$S/device_state.xml"
        chown -R 1000:1000 "$S"; chmod 700 "$S"; chmod 600 "$S/device_state.xml"
        restorecon -R "$S" 2>&1
        semua disable
        ls -lZ "$S/device_state.xml" 2>&1
    else
        echo "Aplikasinya tidak ada di ROM ini, tidak ada yang diubah."
    fi
    echo; echo "######## APEX"
    mount | grep devicelock
    ls -l "$D"/system/apex/com.android.devicelock* "$D"/data/apex/decompressed "$D"/data/apex/active 2>&1 | head -n 40
    for f in "$D"/apex/com.android.devicelock/priv-app/*/DeviceLockController.apk; do
        ls -l "$f"; sha1sum "$f"; echo "dex: $(cek_dex "$f" classes.dex)"
        head -c 16 "$T" | od -An -tx1
    done
} > "$F" 2>&1

echo "2/2  Memeriksa berkas aplikasi lain di ROM (sekitar 1-3 menit)..."
{
    echo; echo "######## APLIKASI RUSAK"
    n=0; r=0
    for f in "$D"/apex/*/app/*/*.apk "$D"/apex/*/priv-app/*/*.apk "$D"/system/app/*/*.apk "$D"/system/priv-app/*/*.apk \
             "$D"/system_ext/app/*/*.apk "$D"/system_ext/priv-app/*/*.apk "$D"/product/app/*/*.apk "$D"/product/priv-app/*/*.apk; do
        [ -f "$f" ] || continue
        case "$f" in "$D"/apex/*) x=${f#"$D"/apex/}; case "${x%%/*}" in *@*) continue ;; esac ;; esac   # salinan nama berversi
        for d in classes.dex classes2.dex classes3.dex; do
            h=$(cek_dex "$f" $d); [ -n "$h" ] || break
            n=$((n + 1))
            [ "$h" = ok ] || { r=$((r + 1)); echo "$h $d $f"; }
        done
    done
    echo "diperiksa $n dex, rusak $r"
    echo; echo "######## AKHIR"
} >> "$F" 2>&1
: > "$T"
echo "SELESAI. Kirim berkas ini: Download/devicelock.txt, lalu restart HP."
