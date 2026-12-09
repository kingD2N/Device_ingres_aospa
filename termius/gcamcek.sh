#!/system/bin/sh
# Cek GCam AGC (com.agc.gcam92) yang "Kamera terus berhenti" setelah dipasang ke system.
# Hanya membaca, tidak mengubah apa pun. Dijalankan sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/gcamcek.sh
# Hasil: /sdcard/Download/gcamcek.txt

P=com.agc.gcam92
O=/sdcard/Download/gcamcek.txt

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check package 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (package) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

BB=""
for b in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    [ -x "$b" ] && BB=$b && break
done

c() { "$@" </dev/null 2>&1 | cat; }

{
echo "== gcamcek $(date '+%Y-%m-%d %H:%M:%S')"
echo "ROM    : $(getprop ro.build.display.id)"
echo "Android: $(getprop ro.build.version.release) | kernel: $(uname -r)"
echo

A=$(c pm path "$P" | sed -n 's/^package://p' | head -n 1)
if [ -z "$A" ]; then
    echo "[TIDAK] $P tidak terpasang. Paket kamera yang ada:"
    c pm list packages -f | grep -iE 'cam|agc' | sed 's/^/   /'
    exit 0
fi
D=${A%/*}
echo "APK     : $A"
echo "[dumpsys package]"
c dumpsys package "$P" | grep -E 'versionName=|codePath=|legacyNativeLibraryDir=|primaryCpuAbi=|pkgFlags=|privateFlags=|installerPackageName=|  User 0:' \
    | sed 's/^ */   /' | head -n 14
echo

# Dari mana APK ini: partisi system/product asli atau modul KernelSU/Magisk?
echo "[asal file]"
for m in /data/adb/modules/*; do
    [ -d "$m" ] || continue
    for sub in "$D" "/system$D"; do
        if [ -e "$m$sub" ]; then
            echo "   modul: ${m##*/} ($m$sub)"
            [ -f "$m/disable" ] && echo "   (modul ini dinonaktifkan)"
        fi
    done
done
c ls -la "$D" | sed 's/^/   /'
echo

# Library native: APK ini menyimpan sebagian besar .so terkompresi. Aplikasi sistem
# (belum di-update) tidak mengekstraknya, jadi harus ada di <folder>/lib/arm64/.
NLD=$(c dumpsys package "$P" | sed -n 's/^ *legacyNativeLibraryDir=//p' | head -n 1)
LIBDIR="$NLD/arm64"
echo "[library native]"
echo "   folder yang dipakai: $LIBDIR"
if [ -n "$BB" ]; then
    LIST=$("$BB" unzip -l "$A" 2>/dev/null | sed -n 's#.*lib/arm64-v8a/\([^/]*\.so\)$#\1#p')
    n=0; miss=0
    for l in $LIST; do
        n=$((n + 1))
        if [ ! -f "$LIBDIR/$l" ] && [ ! -f "$D/lib/arm64/$l" ]; then
            miss=$((miss + 1)); echo "   hilang: $l"
        fi
    done
    echo "   .so di dalam APK: $n | tidak ada di folder library: $miss"
    echo "   isi APK (Stored = tidak terkompresi, Defl = terkompresi):"
    "$BB" unzip -lv "$A" 2>/dev/null | grep 'lib/arm64-v8a/' | awk '{print "     " $2 " " $8}' | head -n 30
else
    miss=-1
    echo "   busybox tidak ada, daftar .so di APK tidak bisa dibaca"
    c ls -la "$LIBDIR" | sed 's/^/   /'
fi
echo

echo "[log crash]"
c logcat -b crash -d | grep -A 30 "$P" | tail -n 60 | sed 's/^/   /'
echo "[log library]"
c logcat -d | grep -iE 'UnsatisfiedLinkError|dlopen failed|couldn.t find "lib|library ".*" not found' | tail -n 15 | sed 's/^/   /'
echo

if [ "$miss" -gt 0 ] 2>/dev/null; then
    echo "KESIMPULAN: $miss library native GCam tidak ada di $D/lib/arm64, jadi GCam crash saat dibuka."
elif [ "$miss" = 0 ]; then
    echo "KESIMPULAN: library native lengkap; lihat [log crash] untuk penyebab lain."
fi
} > "$O" 2>&1

echo "Selesai. Hasil: $O"
tail -n 3 "$O"
