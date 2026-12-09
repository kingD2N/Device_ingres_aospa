#!/system/bin/sh
# Kernel 6.6 (EvoX): fps66k membuktikan SDM sendiri yang menolak hardware composition.
# Dengan blur mati dan dekorasi layar mati pun, SurfaceFlinger meminta DEVICE untuk semua
# lapisan tapi SDM hanya memakai GPU_TARGET. Rekam alasannya: log debug SDM (lewat
# display.qservice), error driver layar di dmesg, dan daftar plane DRM kalau debugfs ada.
# Blur dimatikan sebentar selama uji dan dikembalikan di akhir, log debug SDM dimatikan lagi.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66l.sh
# Hasil: /sdcard/Download/fps66l.txt dan /sdcard/Download/fps66l-sdm.txt (log SDM lengkap)

O=/sdcard/Download/fps66l.txt
L=/sdcard/Download/fps66l-sdm.txt

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check window 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (window) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

# perintah binder (settings/dumpsys/cmd) gagal kalau stdout langsung file di /sdcard
c() { "$@" </dev/null 2>&1 | cat; }
vib() {
    n=$1
    while [ $n -gt 0 ]; do
        cmd vibrator_manager synced -f oneshot 250 </dev/null >/dev/null 2>&1 \
            || cmd vibrator_manager synced oneshot 250 </dev/null >/dev/null 2>&1
        sleep 0.6
        n=$((n - 1))
    done
}
qs() { vndservice call display.qservice 15 i32 0 i32 "$1" i32 "$2" </dev/null 2>&1 | cat; }

BLUR0=$(c wm disable-blur)
c wm disable-blur 1 >/dev/null

echo "Uji 10 detik dengan log debug SDM. Urutannya:"
echo " 1. Dalam 5 detik pindah ke layar utama (keyboard tertutup)."
echo " 2. HP bergetar 1x: geser halaman layar utama kiri-kanan terus sampai bergetar 2x."
echo " 3. Kembali ke sini dan tunggu tulisan selesai."
sleep 5

K0=$(cut -d' ' -f1 /proc/uptime)
CP=$(pidof vendor.qti.hardware.display.composer-service)
T0=$(date '+%m-%d %H:%M:%S.000')
R1=$(qs 1 2)
vib 1
sleep 10
vib 2
R0=$(qs 0 0)
sleep 1

logcat -b all -d -v threadtime -T "$T0" 2>/dev/null \
    | awk -v p="$CP" '$3 == p' | grep -vE "ToneMappingCore|HdrAlgorithm::SetXMLParameters" > "$L"

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "blur awal: $(echo "$BLUR0" | tr '\n' ' ')"
echo "composer pid: $CP"
echo "qservice debug on: $R1"
echo "qservice debug off: $R0"
echo "log SDM: $(wc -l < "$L") baris (lengkap di $L)"

echo "== kata kunci keputusan komposisi di log SDM"
grep -iE "strateg|fallback|gpu comp|gpu_comp|fail|unsupport|not support|reject|invalid|error|resource|pipe|ubwc|format|bandwidth|clk|clock|mixer|stage|split|validate|test.?only|atomic|commit|constraint|scal|downscale|rotat|cache|idle" "$L" \
    | sed -E 's/^[0-9-]+ [0-9:.]+ +[0-9]+ +[0-9]+ //' | sort | uniq -c | sort -rn | head -80

echo "== 120 baris log SDM pertama selama uji"
head -120 "$L" | cut -c1-260

echo "== error driver layar (dmesg) selama uji"
dmesg 2>/dev/null | sed -n 's/^\[ *\([0-9][0-9]*\.[0-9]*\)\].*/\1 &/p' | awk -v t0="$K0" '$1+0 >= t0+0' \
    | cut -d' ' -f2- | grep -iE "sde|drm|dsi|msm_|mdp|plane|crtc|rsc|ubwc|bw|clk" | tail -80

echo "== plane DRM (debugfs)"
if [ -d /sys/kernel/debug/dri/0 ]; then
    ls /sys/kernel/debug/dri/0 2>&1 | tr '\n' ' '; echo
    grep -E "plane\[|crtc=|fb=|format=|crtc\[|enable=|active=" /sys/kernel/debug/dri/0/state 2>&1 | head -80
else
    echo "debugfs dri tidak ada"
fi
grep -E "plane|sspp|SSPP" /sys/kernel/debug/dri/0/debug/hw_cfg 2>/dev/null | head -20
} > "$O" 2>&1

case "$BLUR0" in
    *"Blur enabled: true"*) c wm disable-blur 0 >/dev/null ;;
esac
echo "== dikembalikan: blur $(c wm disable-blur | tr '\n' ' ')" >> "$O"
echo "selesai: $O dan $L"
