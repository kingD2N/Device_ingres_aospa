#!/system/bin/sh
# Kamera MIUI mode Foto di EvoX kernel 6.6: uji SELinux + rekam log OpenCL.
#
# Provider kamera abort di libmibokeh_855.so (yuv_color_lookup.cpp:132
# "error to build program -6", CL_OUT_OF_HOST_MEMORY). Driver GPU V@0800.70 dan
# V@0800.77 sama-sama gagal, jadi dugaan terkuat: akses HAL kamera ke GPU/memori
# diblokir SELinux, bukan compiler OpenCL.
#
# Script ini menguji 2 kali:
#   1. SELinux Enforcing (normal)
#   2. SELinux Permissive sementara (dikembalikan otomatis di akhir)
# Kalau mode Foto jalan di uji 2, penyebabnya SELinux dan aturan yang kurang
# ikut tercatat di hasil.
#
# Dijalankan di HP (EvoX 6.6) sebagai root, terminal MT Manager setelah su:
#   sh /sdcard/Download/cam66c.sh
# Hasil: /sdcard/Download/cam66c.txt (+ log lengkap cam66c-full-1/2.txt)

O=/sdcard/Download/cam66c.txt
D=/data/local/tmp
P=persist.vendor.camera.LEUELCPPLO
DETIK=35

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan sebagai root (ketik su dulu)."
    exit 1
fi

RP=/data/adb/ksu/bin/resetprop
[ -x "$RP" ] || RP=/data/adb/magisk/resetprop
[ -x "$RP" ] || RP=$(command -v resetprop 2>/dev/null)
setp() { if [ -n "$RP" ]; then "$RP" "$1" "$2"; else setprop "$1" "$2"; fi; }

SE_AWAL=$(getenforce)
PROP_AWAL=$(getprop $P)

pulihkan() {
    [ "$SE_AWAL" = "Enforcing" ] && setenforce 1
    if [ -n "$PROP_AWAL" ]; then setp $P "$PROP_AWAL"
    elif [ -n "$RP" ]; then "$RP" -d $P 2>/dev/null || "$RP" $P 0
    else setprop $P 0; fi
    pkill -f camera.provider 2>/dev/null
}
trap pulihkan EXIT INT TERM

# rekam <nomor> : restart provider, tunggu pengguna membuka kamera, simpan log
rekam() {
    am force-stop com.android.camera 2>/dev/null
    pkill -f camera.provider 2>/dev/null
    sleep 4
    T0=$(date '+%m-%d %H:%M:%S.000')
    echo
    echo "== UJI $1 ($(getenforce)) =="
    echo "Buka kamera MIUI di mode FOTO sekarang, tunggu sampai preview tampil"
    echo "atau muncul 'Tidak dapat terhubung ke kamera', lalu kembali ke sini."
    i=$DETIK
    while [ $i -gt 0 ]; do printf '\r  sisa %2d detik ' $i; sleep 1; i=$((i - 1)); done
    echo
    logcat -b all -d -v threadtime -T "$T0" > "$D/cam66c-full-$1.txt" 2>/dev/null
    dmesg > "$D/cam66c-dmesg-$1.txt" 2>/dev/null
}

# hasil <nomor> : GAGAL / BERHASIL / KAMERA TIDAK DIBUKA
hasil() {
    F="$D/cam66c-full-$1.txt"
    if grep -q -E "error to build program|yuv_color_lookup" "$F"; then echo "GAGAL (error OpenCL)"
    elif grep -E "Fatal signal|Abort message" "$F" | grep -q -i -E "camera|provider"; then echo "GAGAL (provider kamera crash)"
    elif grep -q -i -E "com\.android\.camera|MiuiCamera" "$F"; then echo "BERHASIL (tidak ada error OpenCL/crash)"
    else echo "KAMERA TIDAK DIBUKA (ulangi)"; fi
}

echo "Uji kamera MIUI mode Foto, kernel $(uname -r), SELinux awal: $SE_AWAL"
setp $P 4

rekam 1
H1=$(hasil 1)
echo "Hasil uji 1: $H1"

setenforce 0
rekam 2
H2=$(hasil 2)
echo "Hasil uji 2: $H2"

pulihkan
trap - EXIT INT TERM

{
echo "== ringkasan"
echo "uji 1 (Enforcing) : $H1"
echo "uji 2 (Permissive): $H2"
echo "SELinux sekarang  : $(getenforce) (awal: $SE_AWAL)"
echo
echo "== versi"
echo "build : $(getprop ro.build.date)"
echo "rom   : $(getprop org.evolution.version 2>/dev/null) $(getprop ro.build.display.id)"
echo "kernel: $(uname -r)"
echo "driver GLES : $(grep -a -o -m1 'V@[0-9]*\.[0-9]*' /vendor/lib64/egl/libGLESv2_adreno.so | head -1)"
for f in /vendor/lib64/libOpenCL_adreno.so /vendor/lib64/libOpenCL.so /vendor/lib64/libCB.so; do
    [ -f "$f" ] && echo "$(basename $f): $(grep -a -o -m1 'V@[0-9]*\.[0-9]*' "$f" | head -1)"
done
echo "provider: $(ls /vendor/bin/hw/ | grep -i camera.provider | tr '\n' ' ')"
echo
for n in 1 2; do
    F="$D/cam66c-full-$n.txt"
    echo "==================== UJI $n ===================="
    echo "== OpenCL build log"
    grep -A40 "OpenCL build log" "$F" | head -60
    echo "== error mibokeh / OpenCL"
    grep -i -E "error to |yuv_color|clut|opencl|CL_OUT|Check failed|Abort message" "$F" | tail -40
    echo "== SELinux ditolak (kamera / GPU)"
    { grep -h "avc:" "$F" "$D/cam66c-dmesg-$n.txt" 2>/dev/null; } \
        | grep -i -E "camera|cameraserver|gpu_device|kgsl|dma_heap|ion|hal_camera|vendor_qti" \
        | sed 's/.*avc:/avc:/' | sort | uniq -c | sort -rn | head -60
    echo "== crash"
    grep -E "Fatal signal|Abort message|#0[0-9] pc" "$F" | head -30
done
} > "$O" 2>&1

cp "$D/cam66c-full-1.txt" /sdcard/Download/cam66c-full-1.txt 2>/dev/null
cp "$D/cam66c-full-2.txt" /sdcard/Download/cam66c-full-2.txt 2>/dev/null
echo
echo "selesai: $O"
echo "Kirim cam66c.txt, cam66c-full-1.txt dan cam66c-full-2.txt dari folder Download."
