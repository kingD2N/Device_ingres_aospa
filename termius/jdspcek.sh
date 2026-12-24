#!/system/bin/sh
# jdspcek: cek kenapa notifikasi tetap JamesDSP ("Pemroses audio aktif") masih muncul (24/12/2026).
# HANYA MEMBACA. Jalankan di MT Manager setelah su. Hasil: /sdcard/Download/jdspcek.txt

OUT=/sdcard/Download/jdspcek.txt
[ "$(id -u)" = 0 ] || { echo "Jalankan su dulu."; exit 1; }

{
    echo "jdspcek $(date) | $(getprop ro.build.display.id) | build $(getprop ro.build.date)"

    echo "--- Ingres Parts terpasang"
    apk=$(pm path org.ingres.parts 2>/dev/null | cat | head -n 1 | sed 's/^package://')
    echo "apk: ${apk:-TIDAK ADA}"
    if [ -n "$apk" ]; then
        ls -l "$apk"
        # Versi dengan perbaikan notifikasi JamesDSP memuat teks ini di kodenya.
        UZ=unzip; command -v unzip >/dev/null 2>&1 || UZ="/data/adb/ksu/bin/busybox unzip"
        n=$($UZ -p "$apk" 'classes*.dex' 2>/dev/null | grep -c "Notifikasi tetap JamesDSP disembunyikan")
        [ "${n:-0}" = 0 ] && n=$(grep -c "Notifikasi tetap JamesDSP disembunyikan" "$apk" 2>/dev/null)
        echo "kode sembunyikan notifikasi JamesDSP ada: $n (0 = ROM belum memuat perbaikan)"
    fi
    dumpsys package org.ingres.parts 2>/dev/null | cat | grep -E "STATUS_BAR_SERVICE|lastUpdateTime|versionName" | head -n 5

    echo "--- setelan Ingres Parts (jdsp_notif_hidden)"
    grep -h "jdsp_notif_hidden" /data/user/0/org.ingres.parts/shared_prefs/*.xml /data/user_de/0/org.ingres.parts/shared_prefs/*.xml 2>/dev/null || echo "(belum ada)"

    echo "--- kanal notifikasi JamesDSP"
    dumpsys notification 2>/dev/null | cat | grep -E "NotificationChannel\{.*mId='service_status'" | head -n 2 | cut -c1-1500
    echo "--- preferensi notifikasi paket JamesDSP (fixedImportance = kunci sistem)"
    dumpsys notification 2>/dev/null | cat | grep -iE "AppSettings: james\.dsp|pkg=james\.dsp.*(importance|fixed)|james\.dsp.*fixedImportance" | head -n 4 | cut -c1-600
    echo "--- izin notifikasi JamesDSP (SYSTEM_FIXED = dikunci sistem)"
    dumpsys package james.dsp 2>/dev/null | cat | grep -m 3 "POST_NOTIFICATIONS"
    echo "--- tanda tangan JamesDSP vs platform"
    dumpsys package james.dsp 2>/dev/null | cat | grep -m 2 -E "signatures=|codePath="

    echo "--- log Ingres Parts tentang JamesDSP"
    logcat -d -s IngresParts 2>/dev/null | cat | grep -i "jamesdsp" | tail -n 15
    echo "--- semua log Ingres Parts (60 baris terakhir)"
    logcat -d -s IngresParts 2>/dev/null | cat | tail -n 60 | cut -c1-300
    echo "--- crash / error terkait org.ingres.parts"
    logcat -d -b crash,main 2>/dev/null | cat | grep -iE "org\.ingres\.parts|NotificationManager.*ingres|ingres.*SecurityException" | tail -n 20 | cut -c1-300
    echo "--- uid JamesDSP"
    dumpsys package james.dsp 2>/dev/null | cat | grep -m 2 -E "userId=|appId="

    echo "SELESAI"
} > "$OUT" 2>&1
echo "Selesai. Kirim Download/jdspcek.txt"
