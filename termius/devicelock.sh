#!/system/bin/sh
# DeviceLockController terus berhenti: matikan aplikasinya dengan cara bawaan Android (status "selesai",
# seperti HP yang tidak terikat cicilan).
#
#   sh devicelock.sh           matikan
#   sh devicelock.sh periksa   catat berkas aplikasi ROM yang rusak (1-3 menit), tidak mengubah apa pun
#   sh devicelock.sh balik     kembalikan seperti semula
#
# Aplikasinya TIDAK dihapus: kalau hilang, system_server gagal mulai dan HP bootloop.
# Jalankan di terminal MT Manager setelah `su`. Hasil: Download/devicelock.txt
D=${DEVICELOCK_ROOT:-}
F=${DEVICELOCK_HASIL:-/sdcard/Download/devicelock.txt}
P=com.android.devicelockcontroller
S=$D/data/system/device_lock
PM=${DEVICELOCK_PM:-/system/bin/pm}
cd / || exit 1

# pm menitipkan stdin/stdout/stderr ke system_server. Kalau salah satunya berkas di /sdcard, SELinux
# menolak dan perintahnya gagal ("Failed transaction"), jadi ketiganya selalu lewat pipa.
apm() { "$PM" "$@" 2>&1 </dev/null | cat; }

# Jalankan perintah dengan UID lain: su bawaan root, atau busybox milik KernelSU/APatch/Magisk.
sebagai() {
    uid=$1; shift
    if [ "$(su "$uid" -c 'id -u' 2>/dev/null </dev/null)" = "$uid" ]; then
        su "$uid" -c "$*" 2>&1 </dev/null | cat; return
    fi
    for b in "$D"/data/adb/ksu/bin/busybox "$D"/data/adb/ap/bin/busybox "$D"/data/adb/magisk/busybox; do
        [ -x "$b" ] && { "$b" setuidgid "$uid" "$@" 2>&1 </dev/null | cat; return; }
    done
    echo "Tidak ada su/busybox untuk berganti UID."
}

# Aplikasi ini melindungi dirinya lewat kebijakan admin HP, jadi root pun ditolak ("Cannot disable a
# protected package"). Yang dikecualikan sistem hanya aplikasinya sendiri, maka perintahnya dijalankan
# dengan UID aplikasi itu. Untuk semua pengguna (profil kerja, aplikasi ganda, ruang privasi): selama ada
# satu yang belum dimatikan, sistem menghidupkannya lagi di pengguna utama.
semua() {
    for u in $(apm list users | sed -n 's/.*UserInfo{\([0-9]*\):.*/\1/p' | sort -rn); do
        a=$(apm list packages -U --user "$u" $P | sed -n "s/^package:$P uid:\([0-9]*\).*/\1/p" | head -n 1)
        [ -n "$a" ] || continue   # tidak terpasang di pengguna ini
        sebagai "$a" "$PM" "$1" --user "$u" $P | head -n 3
    done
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

if [ "$1" = periksa ]; then
    echo "Memeriksa berkas aplikasi di ROM (sekitar 1-3 menit)..."
    {
        echo "######## $(date)"; getprop ro.build.version.incremental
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
    } > "$F" 2>&1
    : > "$T"
    echo "SELESAI. Hasil: Download/devicelock.txt"
    exit 0
fi

jalur=$(apm path $P)
case "$jalur" in
    package:*) ;;
    *)  if ls "$D"/apex/com.android.devicelock/priv-app/*/DeviceLockController.apk >/dev/null 2>&1; then
            echo "GAGAL menghubungi pengelola paket, tidak ada yang diubah: $jalur"; exit 1
        fi
        echo "Aplikasinya tidak ada di ROM ini, tidak ada yang diubah."; exit 0 ;;
esac

mkdir -p "$S"
echo '<?xml version="1.0" encoding="UTF-8" standalone="yes" ?><device_state is_device_finalized="true" />' > "$S/device_state.xml"
chown -R 1000:1000 "$S"; chmod 700 "$S"; chmod 600 "$S/device_state.xml"
restorecon -R "$S" >/dev/null 2>&1
semua disable
if apm list packages -d --user 0 | grep -q "^package:$P\$"; then
    echo "SELESAI: DeviceLockController sudah mati. Restart HP."
else
    echo "GAGAL: aplikasinya masih hidup (HP tetap aman direstart). Kirim screenshot layar ini."; exit 1
fi
