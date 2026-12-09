#!/system/bin/sh
# Kamera MIUI mode Foto di kernel 6.6: provider kamera abort di
#   libmibokeh_855.so yuv_color_lookup.cpp:132 "error to build program -6"
# Script ini menyalakan log debug mibokeh (property persist.vendor.camera.LEUELCPPLO,
# dibaca libmibokeh) supaya "OpenCL build log" dari compiler GPU V@0800 ikut tercatat,
# lalu mematikannya lagi di akhir.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/cam66b.sh
# Hasil: /sdcard/Download/cam66b.txt

O=/sdcard/Download/cam66b.txt
FULL=/data/local/tmp/cam66b-full.txt
P=persist.vendor.camera.LEUELCPPLO

RP=/data/adb/ksu/bin/resetprop
[ -x "$RP" ] || RP=$(command -v resetprop 2>/dev/null)
setp() { if [ -n "$RP" ]; then "$RP" "$1" "$2"; else setprop "$1" "$2"; fi; }

old=$(getprop $P)
setp $P 4
echo "Log debug mibokeh: $P=$(getprop $P) (sebelumnya: ${old:-kosong})"

# provider kamera dimulai ulang supaya membaca property baru
pkill -f camera.provider-service 2>/dev/null
sleep 3
T0=$(date '+%m-%d %H:%M:%S.000')

echo "Rekaman 30 detik dimulai."
echo "Sekarang buka kamera MIUI di mode FOTO, tunggu sampai muncul"
echo "'Tidak dapat terhubung ke kamera', lalu kembali ke sini."
sleep 30

logcat -b all -d -v threadtime -T "$T0" > "$FULL" 2>/dev/null

# kembalikan property
if [ -n "$old" ]; then setp $P "$old"
elif [ -n "$RP" ]; then "$RP" -d $P 2>/dev/null || "$RP" $P 0
else setprop $P 0; fi

{
echo "== property: $P=$(getprop $P) (dipakai selama rekaman: 4)"
echo "== OpenCL build log (compiler GPU)"
grep -A80 "OpenCL build log" "$FULL" | head -300
echo "== color lookup / mibokeh"
grep -iE "color lookup|yuv_color|clut|Check failed|Abort message|error to " "$FULL" | tail -80
echo "== log mibokeh (tag native) dari provider kamera"
for pid in $(grep -E "Fatal signal|OpenCL build log|yuv_color_lookup" "$FULL" | grep -v " DEBUG " | awk '{print $3}' | sort -u | head -3); do
    echo "-- pid $pid"
    awk -v p="$pid" '$3 == p' "$FULL" | grep -iE " native|mibokeh|opencl|mace" | tail -150
done
echo "== crash"
grep -E "Fatal signal|Abort message|#0[0-9] pc" "$FULL" | head -40
} > "$O" 2>&1

cp "$FULL" /sdcard/Download/cam66b-full.txt 2>/dev/null
echo "selesai: $O (log lengkap: /sdcard/Download/cam66b-full.txt)"
