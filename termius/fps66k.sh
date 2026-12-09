#!/system/bin/sh
# Kernel 6.6 (EvoX): dengan blur jendela mati, SurfaceFlinger meminta DEVICE untuk semua
# lapisan tapi SDM mengubah semuanya ke CLIENT (fps66j). SDM juga tidak memakai lapisan
# sudut membulat hardware ("RC HW Mask Layer Idx: [] of [ScreenDecorHwcOverlay]").
# Uji A/B dengan blur jendela MATI di kedua fase (supaya blur tidak ikut memaksa GPU):
# fase A dekorasi layar normal, fase B dekorasi layar dimatikan sementara
# (debug.disable_screen_decorations=true, SystemUI dimulai ulang). Catat hasil SDM.
# Blur dan dekorasi dikembalikan di akhir; property debug.* juga hilang setelah reboot.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66k.sh
# Hasil: /sdcard/Download/fps66k.txt

O=/sdcard/Download/fps66k.txt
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
    c dumpsys SurfaceFlinger > /data/local/tmp/fps66k-sf.txt
    echo "-- permintaan SurfaceFlinger / hasil HWC"
    sed -n '/------------HWC----------------/,/---------client target/p' /data/local/tmp/fps66k-sf.txt \
        | grep "composition:" | sed -E 's/ +/ /g; s/ alpha:.*//' | cut -c1-150
    echo "-- SDM"
    sed -n '/------------SDM----------------/,/Color Sampling/p' /data/local/tmp/fps66k-sf.txt \
        | grep -E "RC HW Mask|^\| +[0-9 ]+\||^\| +\| " | cut -c1-150
    grep -c "forceClientComposition=true" /data/local/tmp/fps66k-sf.txt | sed 's/^/lapisan dipaksa GPU oleh SurfaceFlinger: /'
}

phase() {
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    dumpsys gfxinfo com.android.launcher3 reset >/dev/null 2>&1
    vib 1
    sleep 8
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

BLUR0=$(c wm disable-blur)
c wm disable-blur 1 >/dev/null

echo "Uji A/B komposisi layar, blur dimatikan sementara (sekitar 1 menit). Urutannya:"
echo " 1. Dalam 5 detik pindah ke layar utama (keyboard tertutup)."
echo " 2. HP bergetar 1x: geser halaman layar utama kiri-kanan dan buka-tutup laci"
echo "    aplikasi, terus selama 15 detik sampai HP bergetar 2x. Jangan buka Recents."
echo " 3. Status bar hilang sebentar (SystemUI dimulai ulang), tunggu getar 1x lagi,"
echo "    lalu ulangi gerakan yang sama sampai getar 2x."
echo " 4. Kembali ke sini; SystemUI dimulai ulang sekali lagi (setelan dikembalikan)."
sleep 5

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "blur awal: $(echo "$BLUR0" | tr '\n' ' ')"
echo "blur selama uji: $(c wm disable-blur | tr '\n' ' ')"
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
case "$BLUR0" in
    *"Blur enabled: true"*) c wm disable-blur 0 >/dev/null ;;
esac
rm -f /data/local/tmp/fps66k-sf.txt
echo "== dikembalikan: $P=$(getprop $P), blur: $(c wm disable-blur | tr '\n' ' ')" >> "$O"
echo "selesai: $O"
