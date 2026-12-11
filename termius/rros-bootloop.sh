#!/system/bin/sh
# Ringkasan penyebab bootloop ROM (RROS dan ROM lain) di ingres. Hanya membaca.
# Bisa dijalankan di terminal OrangeFox/TWRP atau di MT Manager setelah su:
#   sh /sdcard/Download/rros-bootloop.sh
# Kalau log sudah disalin dulu di recovery ke /sdcard/Download/rros-bootloop/ (pstore,
# dropbox, tombstones, uiderrors.txt), salinan itu yang dibaca; kalau belum, dibaca langsung.
# Ringkasan: /sdcard/Download/rros-bootloop/ringkasan.txt

D=/sdcard/Download/rros-bootloop
O=$D/ringkasan.txt
mkdir -p "$D" || { echo "Tidak bisa menulis $D (data belum terbaca / belum root?)"; exit 1; }

# sumber log: salinan di $D kalau ada, kalau tidak langsung dari sistem
PS=$D/pstore;   [ -d "$PS" ] || PS=/sys/fs/pstore
DB=$D/dropbox;  [ -d "$DB" ] || DB=/data/system/dropbox
TB=$D/tombstones; [ -d "$TB" ] || TB=/data/tombstones
UE=$D/uiderrors.txt; [ -f "$UE" ] || UE=/data/system/uiderrors.txt

baca() { case "$1" in *.gz) zcat "$1" 2>/dev/null ;; *) cat "$1" 2>/dev/null ;; esac; }
waktu() {   # nama entri dropbox "jenis@<epoch ms>.txt[.gz]" -> tanggal
    ms=${1#*@}; ms=${ms%%.*}
    date -d "@$((ms / 1000))" '+%d-%m %H:%M:%S' 2>/dev/null || echo "$ms"
}

{
echo "== Kernel & init boot terakhir yang gagal (pstore)"
if ls "$PS"/console-ramoops* >/dev/null 2>&1; then
    cat "$PS"/console-ramoops* 2>/dev/null \
        | grep -a -E 'Critical process|crashed [0-9]+ times|exited [0-9]+ times|Kernel panic|BUG:|Unable to handle|sys\.powerctl|reboot,|init: Service .* (exited|received signal|killed)|Watchdog|apexd.*(fail|error)|Failed to mount|zygote.*(died|exited)|system_server.*(died|crash)' \
        | tail -n 30
else
    echo "(pstore kosong: log boot gagal sudah tertimpa, salin di recovery sebelum boot lagi)"
fi
echo

echo "== Crash sistem terbaru (dropbox)"
if [ -d "$DB" ]; then
    n=0
    for f in $(ls -t "$DB" 2>/dev/null | grep -E '^(system_server_crash|system_server_native_crash|system_server_watchdog|system_server_wtf|system_app_crash|system_app_native_crash|SYSTEM_TOMBSTONE|SYSTEM_RESTART|SYSTEM_FSCK|data_app_crash)@'); do
        n=$((n + 1)); [ $n -gt 6 ] && break
        echo "-- ${f%%@*}  ($(waktu "$f"))"
        baca "$DB/$f" | grep -a -v -E '^(Build|Foreground|Process-Runtime|Loading-Progress|Dropped-Count|Uptime|Boot):' \
            | grep -a -m 14 -E 'Process:|Package:|Exception|Error|Caused by|Cmd line|>>> |signal|Abort message|at com\.|at android\.|at java\.|\*\*\*'
    done
    [ $n = 0 ] && echo "(tidak ada crash sistem di dropbox)"
    echo "-- 12 entri dropbox terbaru:"
    for f in $(ls -t "$DB" 2>/dev/null | head -n 12); do echo "   $(waktu "$f")  ${f%%@*}"; done
else
    echo "(folder dropbox tidak ada)"
fi
echo

echo "== Kesalahan PackageManager (tanda tangan / uid) - uiderrors.txt"
if [ -f "$UE" ]; then tail -n 15 "$UE"; else echo "(tidak ada)"; fi
echo

echo "== Tombstone terbaru"
for f in $(ls -t "$TB" 2>/dev/null | grep -v '\.pb$' | head -n 4); do
    echo "-- $f"
    grep -a -m 3 -E '^Cmd line|>>> |^Abort message' "$TB/$f"
done
echo

echo "== ROM yang terpasang"
for p in /system/build.prop /system_root/system/build.prop /system/system/build.prop; do
    [ -f "$p" ] && { grep -E '^ro\.(build\.(date|tags|type)|lineage\.display\.version|modversion)=' "$p"; break; }
done
} > "$O" 2>&1

cat "$O"
echo
echo "selesai: $O"
