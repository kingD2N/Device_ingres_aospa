#!/system/bin/sh
# Rekam kenapa kamera MIUI mode Foto gagal ("Tidak dapat terhubung ke kamera")
# di EvoX kernel 6.6 dengan driver GPU bawaan V@0800, sementara mode Video jalan.
# Dugaan awal: algoritma foto Xiaomi (libmibokeh_855 dll.) gagal membangun
# program OpenCL ("error to build program -6") lalu provider kamera abort.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/cam66.sh
# Hasil: /sdcard/Download/cam66.txt

O=/sdcard/Download/cam66.txt
FULL=/data/local/tmp/cam66-full.txt
T0=$(date '+%m-%d %H:%M:%S.000')

# perintah binder (dumpsys/cmd) gagal kalau stdout langsung file di /sdcard
c() { "$@" </dev/null 2>&1 | cat; }

echo "Rekaman 30 detik dimulai."
echo "Sekarang buka kamera MIUI di mode FOTO, tunggu sampai muncul"
echo "'Tidak dapat terhubung ke kamera', lalu kembali ke sini."
sleep 30

logcat -b all -d -v threadtime -T "$T0" > "$FULL" 2>/dev/null

{
echo "== versi"
echo "build: $(getprop ro.build.date) / $(getprop org.evolution.version 2>/dev/null)"
echo "kernel: $(uname -r)"
echo "driver GLES: $(grep -a -o -m1 'V@[0-9]*\.[0-9]*' /vendor/lib64/egl/libGLESv2_adreno.so | head -1)"
for f in /vendor/lib64/libOpenCL_adreno.so /vendor/lib64/libOpenCL.so; do
    [ -f "$f" ] && echo "OpenCL $(basename $f): $(grep -a -o -m1 'QUALCOMM build: [^ ]*' "$f" | head -1)"
done
echo "kamera app: $(c dumpsys package com.android.camera | grep -m2 -E 'versionName|codePath' | tr -s ' ' | tr '\n' ' ')"
echo "modul KSU: $(ls /data/adb/modules 2>/dev/null | tr '\n' ' ')"

echo "== library OpenCL / compiler GPU (ada? label?)"
for f in libOpenCL.so libOpenCL_adreno.so libCB.so libllvm-qcom.so libllvm-glnext.so \
         libllvm-qgl.so libadreno_utils.so libgsl.so libq3dtools_adreno.so; do
    p=/vendor/lib64/$f
    if [ -f "$p" ]; then ls -lZ "$p" | awk '{print $5, $6, $NF}'; else echo "TIDAK ADA: $p"; fi
done
ls /vendor/etc/OpenCL/vendors 2>/dev/null && cat /vendor/etc/OpenCL/vendors/* 2>/dev/null

echo "== library algoritma foto Xiaomi"
for d in /vendor/lib64 /system/lib64 /odm/lib64 /system_ext/lib64; do
    ls "$d" 2>/dev/null | grep -iE "mibokeh|mialgo|bokeh|camera.algo|arcsoft|morpho|anc" | sed "s|^|$d/|" | head -40
done

echo "== layanan kamera"
ps -A -o PID,USER,NAME | grep -iE "camera|provider"
getprop | grep -iE "init.svc.*camera|init.svc.*provider"

echo "== baris penting saat membuka kamera"
grep -iE "build program|clBuildProgram|BuildProgram|OpenCL|CL_|mibokeh|yuv_color|Abort message|F DEBUG|Fatal signal|avc: denied|CANNOT LINK|dlopen failed|libCB|llvm|kgsl|out of (host )?memory" "$FULL" | tail -200

echo "== semua log dari proses yang gagal membangun OpenCL / abort"
for pid in $(grep -iE "build program|OpenCL|mibokeh|Fatal signal|Abort message" "$FULL" | awk '{print $3}' | sort -u | head -4); do
    echo "-- pid $pid: $(cat /proc/$pid/cmdline 2>/dev/null | tr '\0' ' ')"
    awk -v p="$pid" '$3 == p' "$FULL" | tail -250
done

echo "== error kamera (CamX / CHI / CameraService)"
grep -E " [EF] " "$FULL" | grep -iE "camx|chi|camera|cam_|mia|algo" | tail -120

echo "== avc denied (dmesg)"
dmesg 2>/dev/null | grep "avc: denied" | tail -40

echo "== dmesg kgsl/kamera"
dmesg 2>/dev/null | grep -iE "kgsl|adreno|gmu|cam_req|cam_isp|camera" | tail -60

echo "== tombstone terbaru"
ls -lt /data/tombstones 2>/dev/null | head -6
T=$(ls -t /data/tombstones/tombstone_[0-9]* 2>/dev/null | grep -v "\.pb$" | head -1)
[ -n "$T" ] && head -120 "$T"

echo "== media.camera"
c dumpsys media.camera | grep -iE "error|disconnect|Device [0-9]|status|open|close" | tail -60
} > "$O" 2>&1

cp "$FULL" /sdcard/Download/cam66-full.txt 2>/dev/null
echo "selesai: $O (log lengkap: /sdcard/Download/cam66-full.txt)"
