#!/system/bin/sh
# Cek penyebab bootloop modul uji driver GPU Adreno V@0842.53 (adreno_v0842_ingres).
# Hanya membaca, tidak mengubah apa pun. Dijalankan sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/gpu0842cek2.sh
# Hasil: /sdcard/Download/gpu0842cek2.txt

O=/sdcard/Download/gpu0842cek2.txt
M=/data/adb/modules/adreno_v0842_ingres

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi

{
echo "== gpu0842cek2 $(date '+%Y-%m-%d %H:%M:%S')"
echo "ROM: $(getprop ro.build.display.id) | kernel: $(uname -r)"
echo "Driver GPU sekarang: $(grep -a -o -m 1 'V@[0-9][0-9][0-9][0-9]\.[0-9]*' /vendor/lib64/egl/libGLESv2_adreno.so | head -n 1)"
echo

echo "[modul]"
if [ -d "$M" ]; then
    ls -la "$M" | sed 's/^/   /'
    [ -f "$M/disable" ] && echo "   status: DIMATIKAN"
    [ -f "$M/remove" ] && echo "   status: akan DIHAPUS saat reboot"
    [ -f "$M/pengaman.log" ] && sed 's/^/   pengaman: /' "$M/pengaman.log"
    [ -f "$M/bootcount" ] && echo "   hitungan boot: $(cat "$M/bootcount")"
    [ -f "$M/status.txt" ] && sed 's/^/   status.txt: /' "$M/status.txt"
else
    echo "   folder modul sudah tidak ada (sudah dihapus)"
fi
echo

# Crash proses native (SurfaceFlinger, composer, aplikasi) tersimpan di tombstone dan
# tetap ada setelah reboot. Ambil yang dibuat 6 jam terakhir.
echo "[tombstone 6 jam terakhir]"
n=0
for t in $(ls -t /data/tombstones/tombstone_[0-9][0-9] 2>/dev/null); do
    find "$t" -mmin -360 2>/dev/null | grep -q . || continue
    n=$((n + 1))
    [ "$n" -gt 8 ] && break
    echo "-- $t ($(date -r "$t" '+%H:%M:%S' 2>/dev/null))"
    grep -a -m 1 '^Cmdline:' "$t"
    grep -a -m 1 '^pid:' "$t"
    grep -a -m 1 '^signal' "$t"
    grep -a -m 1 '^Abort message' "$t"
    grep -a -m 10 -E '^ +#[0-9]+ pc ' "$t"
done
[ "$n" = 0 ] && echo "   tidak ada tombstone dalam 6 jam terakhir"
echo

echo "[dropbox crash sistem 6 jam terakhir]"
find /data/system/dropbox -mmin -360 2>/dev/null | grep -iE 'tombstone|system_server|native_crash|SYSTEM_RESTART|watchdog' \
    | while read -r f; do echo "   $(date -r "$f" '+%H:%M:%S' 2>/dev/null) ${f##*/}"; done | tail -n 20
echo

# Isi crash di dropbox (teks atau .gz): proses, sinyal, pesan abort, 8 frame pertama.
# Tombstone aplikasi GCam (libpairipcore) dilewati supaya crash sistem kelihatan.
ZC=""
for z in /data/adb/ksu/bin/busybox /data/adb/magisk/busybox; do [ -x "$z" ] && ZC="$z zcat" && break; done
[ -n "$ZC" ] || ZC="zcat"
echo "[isi crash sistem 6 jam terakhir]"
k=0
for f in $(ls -t /data/system/dropbox 2>/dev/null); do
    case "$f" in SYSTEM_TOMBSTONE@*.txt*|system_app_native_crash@*|SYSTEM_RESTART@*|system_server_crash@*|system_server_native_crash@*) ;; *) continue ;; esac
    p="/data/system/dropbox/$f"
    find "$p" -mmin -360 2>/dev/null | grep -q . || continue
    case "$f" in *.gz) body=$($ZC "$p" 2>/dev/null) ;; *) body=$(cat "$p" 2>/dev/null) ;; esac
    echo "$body" | grep -aq 'libpairipcore' && continue
    k=$((k + 1))
    [ "$k" -gt 10 ] && break
    echo "-- $(date -r "$p" '+%H:%M:%S' 2>/dev/null) $f"
    echo "$body" | grep -a -m 1 -E '^(Cmdline|Process):'
    echo "$body" | grep -a -m 1 -E '^signal'
    echo "$body" | grep -a -m 2 -E '^Abort message|^Subject|^Reason'
    echo "$body" | grep -a -m 8 -E '^ +#[0-9]+ pc |^ +at '
    case "$f" in SYSTEM_RESTART@*) echo "$body" | head -n 12 ;; esac
done
[ "$k" = 0 ] && echo "   tidak ada crash sistem selain GCam"
echo

# Log kernel boot sebelumnya (kalau boot sebelumnya adalah boot yang gagal)
echo "[log kernel boot sebelumnya: GPU]"
for p in /sys/fs/pstore/console-ramoops-0 /sys/fs/pstore/console-ramoops /proc/last_kmsg; do
    [ -r "$p" ] || continue
    echo "   sumber: $p"
    grep -aiE 'kgsl|adreno|a730|gmu|sqe|gpu fault|iommu|smmu' "$p" | tail -n 40 | sed 's/^/   /'
    break
done
} > "$O" 2>&1

echo "Selesai. Hasil: $O"
