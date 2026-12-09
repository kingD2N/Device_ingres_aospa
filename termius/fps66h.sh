#!/system/bin/sh
# Kernel 6.6 (EvoX): semua lapisan layar digambar GPU (CLIENT), bukan hardware composer.
# Di dump HWC ada lapisan layar penuh "ScreenDecorHwcOverlay" (sudut membulat lewat
# hardware, vendor.display.enable_rc_support=1) paling atas, dan ikut CLIENT.
# Uji A/B: fase A seperti biasa, fase B dengan dekorasi layar SystemUI dimatikan
# sementara (debug.disable_screen_decorations=true, SystemUI dimulai ulang).
# Property dikembalikan di akhir; property debug.* juga hilang sendiri setelah reboot.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66h.sh
# Hasil: /sdcard/Download/fps66h.txt

O=/sdcard/Download/fps66h.txt
P=debug.disable_screen_decorations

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
restart_sysui() {
    kill $(pidof com.android.systemui) 2>/dev/null
    i=0
    while [ $i -lt 20 ] && [ -z "$(pidof com.android.systemui)" ]; do sleep 1; i=$((i + 1)); done
    sleep 8
}

hwc() {
    c dumpsys SurfaceFlinger | sed -n '/HWC layers (top to bottom)/,/^$/p' \
        | grep -vE "^ *-+$|Window Type" | head -40
}

phase() {
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    dumpsys gfxinfo com.android.launcher3 reset >/dev/null 2>&1
    vib 1
    sleep 8
    echo "-- lapisan HWC saat uji (Comp Type)"
    hwc
    sleep 7
    vib 2
    echo "-- timestats"
    c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 \
        | grep -E "^(totalFrames|missedFrames|clientCompositionFrames|clientCompositionReusedFrames|compositionStrategyChanges|refreshRateSwitches|[0-9]+fps =|displayRefreshRate|totalTimelineFrames|jankyFrames|sf[A-Za-z]*JankyFrames|averageRenderEngineTiming|averageFrameDuration)"
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    echo "-- frame launcher"
    c dumpsys gfxinfo com.android.launcher3 | grep -E "Total frames|Janky frames:|90th percentile|99th percentile"
}

echo "Uji A/B komposisi layar (sekitar 1 menit). Urutannya:"
echo " 1. Dalam 5 detik pindah ke layar utama."
echo " 2. HP bergetar 1x: buka Recents, geser kartu, kembali, scroll layar utama,"
echo "    terus selama 15 detik sampai HP bergetar 2x."
echo " 3. Status bar hilang sebentar (SystemUI dimulai ulang), tunggu getar 1x lagi,"
echo "    lalu ulangi gerakan yang sama sampai getar 2x."
echo " 4. Kembali ke sini; SystemUI dimulai ulang sekali lagi (setelan dikembalikan)."
sleep 5

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "blur: $(c wm disable-blur | tr '\n' ' ')"
echo "rc: enable_rc_support=$(getprop vendor.display.enable_rc_support) enable_rounded_corner=$(getprop vendor.display.enable_rounded_corner)"
echo "== FASE A: dekorasi layar normal ($P=$(getprop $P))"
phase
} > "$O" 2>&1

setprop $P true
restart_sysui

{
echo
echo "== FASE B: dekorasi layar dimatikan ($P=$(getprop $P))"
phase
} >> "$O" 2>&1

setprop $P false
restart_sysui
echo "== dikembalikan: $P=$(getprop $P)" >> "$O"
echo "selesai: $O"
