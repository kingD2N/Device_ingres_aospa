#!/system/bin/sh
# Kernel 6.6 (EvoX), lanjutan fps66n: dengan libdisplayqos tambalan aktif (sampai reboot),
# ukur Recents dengan blur NYALA (keadaan sehari-hari) dan catat kenapa lapisan sudut
# membulat (ScreenDecorHwcOverlay) masih dirakit GPU: SDM hanya memakai RC kalau lapisan
# itu paling atas, padahal ScreenDecorOverlay (titik privasi / animasi wajah) ada di atasnya.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66o.sh
# Hasil: /sdcard/Download/fps66o.txt

LIB=/vendor/lib64/libdisplayqos.so
O=/sdcard/Download/fps66o.txt
L=com.android.launcher3
T=/data/local/tmp/fps66o-sf.txt

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check window 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (window) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi
if ! grep -q " $LIB " /proc/1/mountinfo 2>/dev/null; then
    echo "Lib QoS tambalan tidak aktif (HP sudah reboot?). Jalankan fps66n.sh dulu (jalan ke-1),"
    echo "tunggu layar kembali, baru jalankan skrip ini."
    exit 1
fi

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
hwc() {
    c dumpsys SurfaceFlinger > "$T"
    echo "-- permintaan SurfaceFlinger / hasil HWC"
    sed -n '/------------HWC----------------/,/---------client target/p' "$T" \
        | grep "composition:" | sed -E 's/ +/ /g; s/ alpha:.*//' | cut -c1-150
    echo "-- SDM"
    sed -n '/------------SDM----------------/,/Color Sampling/p' "$T" \
        | grep -E "RC HW Mask|^\| +[0-9 ]+\||^\| +\| " | cut -c1-150
    echo "lapisan dipaksa GPU oleh SurfaceFlinger (blur): $(grep -c "forceClientComposition=true" "$T")"
}

echo "Uji Recents dengan blur nyala (sekitar 25 detik). Urutannya:"
echo " 1. Buka 3-4 aplikasi apa saja dulu kalau Recents masih kosong, lalu kembali ke sini."
echo " 2. Dalam 5 detik setelah ini, pindah ke layar utama."
echo " 3. HP bergetar 1x: buka Recents (geser dari bawah dan tahan), geser kartu"
echo "    kiri-kanan, tutup Recents, buka lagi, terus sampai HP bergetar 2x."
echo " 4. Kembali ke sini dan tunggu tulisan selesai."
sleep 5

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "blur: $(c wm disable-blur | tr '\n' ' ')"
echo "lib QoS: $(od -A n -t x1 -j $((0x14218)) -N 4 $LIB | tr -d ' \n') (tambalan 2800b052)"
} > "$O" 2>&1

dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
dumpsys gfxinfo $L reset >/dev/null 2>&1
vib 1
sleep 9
{
echo "== saat Recents (detik ke-9)"
hwc
} >> "$O" 2>&1
sleep 9
vib 2
{
echo "== timestats 18 detik"
c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 \
    | grep -E "^(totalFrames|missedFrames|clientCompositionFrames|clientCompositionReusedFrames|refreshRateSwitches|[0-9]+fps =|displayRefreshRate|totalTimelineFrames|jankyFrames|sf[A-Za-z]*JankyFrames|averageRenderEngineTiming|averageFrameDuration)"
echo "== frame launcher (Recents)"
c dumpsys gfxinfo $L | grep -E "Total frames|Janky frames:|90th percentile|95th percentile|99th percentile|Number Slow"
} >> "$O" 2>&1
dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1

sleep 2
{
echo "== layar utama diam (sesudah uji)"
hwc
echo "== ScreenDecorations (SystemUI)"
c dumpsys activity service com.android.systemui/.SystemUIService > "$T"
sed -n '/ScreenDecorations state:/,+45p' "$T" | cut -c1-200
echo "== setelan terkait"
echo "debug.disable_screen_decorations=$(getprop debug.disable_screen_decorations)"
echo "vendor.display.enable_rounded_corner=$(getprop vendor.display.enable_rounded_corner)"
} >> "$O" 2>&1
rm -f "$T"
echo "selesai: $O"
