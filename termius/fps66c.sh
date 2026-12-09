#!/system/bin/sh
# Cek lanjutan lag ingres (EvoX kernel 6.6): isi profil CPU/GPU per aplikasi
# (Ingres Parts), lalu lapisan layar mana yang terus digambar ulang saat HP diam,
# dengan musik diputar lalu dijeda (dijeda manual oleh pengguna).
# Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/fps66c.sh"
# Hasil: /sdcard/Download/fps66c.txt

O=/sdcard/Download/fps66c.txt
P=com.android.systemui
D=/data/user_de/0/org.ingres.perf/shared_prefs

measure() {
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    dumpsys gfxinfo $P reset >/dev/null 2>&1
    sleep 10
    echo "-- frame SystemUI"
    dumpsys gfxinfo $P | grep -E "Total frames rendered|Janky frames:"
    echo "-- frame per jendela SystemUI (10 detik)"
    dumpsys gfxinfo $P framestats | awk '
        /Window: / { w = $0; sub(/.*Window: /, "", w) }
        /---PROFILEDATA---/ { inside = !inside; next }
        inside && /^[0-9]/ && w != "" { n[w]++ }
        END { for (k in n) print n[k], k }' | sort -rn | head -15
    echo "-- frame per lapisan (SurfaceFlinger, 10 detik)"
    dumpsys SurfaceFlinger --timestats -dump -maxlayers 20 | grep -E "layerName|packageName|totalFrames"
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    echo "-- status musik"
    dumpsys media_session | grep -E "state=PlaybackState" | head -5
}

{
echo "== Ingres Parts CPU/GPU per aplikasi"
ls $D 2>&1
cat $D/perf.xml 2>&1 | head -80
} > "$O" 2>&1

echo "Tahap 1: musik DIPUTAR. Kembali ke layar Home, jangan sentuh HP 20 detik."
sleep 10
{ echo "== tahap 1: musik diputar"; measure; } >> "$O" 2>&1

echo "Tahap 2: JEDA musik sekarang (lewat notifikasi), lalu kembali ke Home dan"
echo "jangan sentuh HP. Rekaman mulai 15 detik lagi."
sleep 15
{ echo "== tahap 2: musik dijeda"; measure; } >> "$O" 2>&1

echo "selesai: $O"
