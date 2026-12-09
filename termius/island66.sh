#!/system/bin/sh
# Dynamic island EvoX tidak muncul saat memutar lagu (EvoX 6.6).
# Rekam setelan island / Bilah Dinamis / lirik, sesi media yang aktif, dan log
# SystemUI saat lagu dijeda lalu diputar lagi.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su), lagu sedang diputar:
#   sh /sdcard/Download/island66.sh
# Hasil: /sdcard/Download/island66.txt

O=/sdcard/Download/island66.txt
FULL=/data/local/tmp/island66-full.txt
T0=$(date '+%m-%d %H:%M:%S.000')

# perintah binder (settings/dumpsys/cmd) gagal kalau stdout langsung file di /sdcard
c() { "$@" </dev/null 2>&1 | cat; }

echo "Rekaman 25 detik dimulai."
echo "Buka aplikasi musik, JEDA lagunya, tunggu 3 detik, PUTAR lagi,"
echo "lalu kembali ke layar utama (biarkan lagu jalan) dan tunggu di sana."
sleep 25

logcat -b all -d -v threadtime -T "$T0" > "$FULL" 2>/dev/null

{
echo "== build"
echo "$(getprop ro.build.date) / $(getprop org.evolution.version 2>/dev/null) / kernel $(uname -r)"
echo "SystemUI: $(ps -A -o PID,ETIME,NAME | grep -E 'com.android.systemui$')"

echo "== setelan island / Bilah Dinamis / lirik (system)"
c settings list system | grep -iE "island|dynamic_bar|lyric|ticker|cutout" | sort
echo "== setelan (secure)"
c settings list secure | grep -iE "island|dynamic_bar|lyric|ticker|media_controls|qs_media" | sort
echo "== setelan (global)"
c settings list global | grep -iE "island|dynamic_bar|lyric" | sort

echo "== sesi media"
c dumpsys media_session | grep -E "^ +[a-zA-Z0-9._]+ [a-zA-Z0-9._/]+ \(userId|package=|active=|state=PlaybackState|metadata:|Sessions Stack|Media button session" | head -40

echo "== crash SystemUI"
logcat -b crash -d 2>/dev/null | grep -A30 -E "com.android.systemui" | tail -80

echo "== log island / media chip / lirik (rekaman ini)"
grep -iE "DynamicIsland|Island|MediaControlChip|QuickAction|PopupChip|AxDynamicBar|DynamicBar|Lyric|MediaDataManager|MediaDataProcessor" "$FULL" | grep -viE "avc: denied" | tail -150

echo "== error SystemUI (rekaman ini)"
SUI=$(pidof com.android.systemui)
awk -v p="$SUI" '$3 == p && ($5 == "E" || $5 == "W" || $5 == "F")' "$FULL" | tail -120

echo "== jendela status bar"
c dumpsys window windows | grep -E "Window #|mHasSurface|isVisible" | grep -A2 -iE "StatusBar" | head -12
} > "$O" 2>&1

cp "$FULL" /sdcard/Download/island66-full.txt 2>/dev/null
echo "selesai: $O (log lengkap: /sdcard/Download/island66-full.txt)"
