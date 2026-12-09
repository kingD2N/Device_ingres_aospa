#!/system/bin/sh
# Rekam kenapa kamera mati setelah modul driver GPU Adreno V@0615.95 dipasang
# di EvoX kernel 6.6 (ingres), plus log kernel boot sebelumnya (layar gelap).
# Dijalankan di HP sebagai root, modul ingres_adreno615 masih aktif:
#   su -c "sh /sdcard/Download/cam615.sh"
# Hasil: /sdcard/Download/cam615.txt

O=/sdcard/Download/cam615.txt
T0=$(date '+%m-%d %H:%M:%S.000')

echo "Rekaman 25 detik dimulai. Sekarang buka kamera MIUI, tunggu 5 detik,"
echo "lalu buka kamera WhatsApp atau Instagram. Setelah itu kembali ke sini."
sleep 25

{
echo "== versi"
getprop ro.build.date
echo "driver: $(grep -a -o -m1 'V@[0-9]*\.[0-9]*' /vendor/lib64/egl/libGLESv2_adreno.so | head -1)"
echo "modul: $(ls /data/adb/modules 2>/dev/null | tr '\n' ' ')"
echo "== label file modul"
ls -Z /vendor/lib64/libOpenCL.so /vendor/lib64/libgsl.so /vendor/lib64/libCB.so \
    /vendor/gpu/kbc 2>&1
echo "== layanan kamera"
getprop | grep -iE "init.svc.*camera|init.svc.*provider"
ps -A | grep -iE "camera|provider"
echo "== log saat membuka kamera"
logcat -b all -d -T "$T0" 2>/dev/null \
    | grep -iE "camx|chi|camera|OpenCL|adreno|kgsl|gsl|avc: denied|CANNOT LINK|dlopen|F DEBUG|Abort|Fatal signal|libCB|GPUOpenCL" \
    | tail -500
echo "== dmesg kgsl/kamera"
dmesg 2>/dev/null | grep -iE "kgsl|adreno|gmu|cam_|camera" | tail -60
echo "== tombstone terbaru"
ls -lt /data/tombstones 2>/dev/null | head -6
T=$(ls -t /data/tombstones/tombstone_[0-9]* 2>/dev/null | grep -v "\.pb$" | head -1)
[ -n "$T" ] && head -60 "$T"
echo "== log kernel boot sebelumnya (pstore)"
for f in /sys/fs/pstore/*; do
    [ -f "$f" ] || continue
    echo "-- $f"
    grep -iE "kgsl|adreno|gmu|gpu|fault|hang|panic|watchdog|sde|drm" "$f" | tail -60
done
} > "$O" 2>&1

echo "selesai: $O"
