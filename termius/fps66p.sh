#!/system/bin/sh
# Kernel 6.6 (EvoX), lanjutan fps66o: Recents dengan blur nyala sangat berat (34% frame
# launcher tersendat, RenderEngine SurfaceFlinger 7,6 ms/frame, "Slow issue draw commands"
# 417 = GPU penuh). Uji A/B Recents blur NYALA vs MATI sambil mencatat clock GPU, beban GPU,
# clock DDR dan clock CPU tiap 0,5 detik: apakah GPU/DDR naik ke clock tinggi atau tertahan.
# Blur dikembalikan di akhir. Tidak butuh libdisplayqos tambalan (boleh sesudah reboot).
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66p.sh
# Hasil: /sdcard/Download/fps66p.txt

O=/sdcard/Download/fps66p.txt
L=com.android.launcher3
G=/sys/class/kgsl/kgsl-3d0
RUN=/data/local/tmp/fps66p.run
S=/data/local/tmp/fps66p.smp

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check window 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (window) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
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
# nilai sysfs satu baris; "-" kalau tidak ada (supaya kolom sampel tidak bergeser)
r() { v=$(cat "$1" 2>/dev/null | head -1 | tr -d '\n'); echo -n "${v:--}"; }

# DDR: bus_dcvs (QCOM 6.x) atau devfreq yang namanya mengandung ddr/llcc
DDR=""
for f in /sys/devices/system/cpu/bus_dcvs/DDR/cur_freq /sys/class/devfreq/*ddr*/cur_freq; do
    [ -f "$f" ] && { DDR=$f; break; }
done
LLCC=""
for f in /sys/devices/system/cpu/bus_dcvs/LLCC/cur_freq /sys/class/devfreq/*llcc*/cur_freq; do
    [ -f "$f" ] && { LLCC=$f; break; }
done

sampler() {
    : > "$S"
    while [ -f "$RUN" ]; do
        echo "$(r $G/devfreq/cur_freq) $(r $G/gpu_busy_percentage | tr -d ' %') $(r $DDR) $(r $LLCC) $(r /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq) $(r /sys/devices/system/cpu/cpufreq/policy4/scaling_cur_freq) $(r /sys/devices/system/cpu/cpufreq/policy7/scaling_cur_freq)" >> "$S"
        sleep 0.5
    done
}
ringkas() {
    echo "-- sampel tiap 0,5 detik: min / rata-rata / maks ($(wc -l < "$S") sampel)"
    awk 'function show(n,i){ if (cnt[i]) printf "%-12s %s / %s / %s\n", n, mn[i], int(sm[i]/cnt[i]), mx[i] }
        { for (i = 1; i <= 7; i++) if ($i ~ /^[0-9]+$/) { v = $i + 0
              if (!cnt[i] || v < mn[i]) mn[i] = v; if (!cnt[i] || v > mx[i]) mx[i] = v; sm[i] += v; cnt[i]++ } }
        END { show("GPU Hz", 1); show("GPU sibuk %", 2); show("DDR", 3); show("LLCC", 4);
              show("CPU0 kHz", 5); show("CPU4 kHz", 6); show("CPU7 kHz", 7) }' "$S"
    echo "-- sebaran clock GPU (MHz: jumlah sampel)"
    awk '$1 ~ /^[0-9]+$/ { n[int($1/1000000)]++ } END { for (k in n) printf "%s:%d ", k, n[k]; print "" }' "$S"
}
phase() {
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    dumpsys gfxinfo $L reset >/dev/null 2>&1
    touch "$RUN"
    sampler &
    vib 1
    sleep 14
    rm -f "$RUN"
    vib 2
    sleep 1
    ringkas
    echo "-- timestats"
    c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 \
        | grep -E "^(totalFrames|missedFrames|clientCompositionFrames|averageRenderEngineTiming|averageFrameDuration|jankyFrames|sfLongGpuJankyFrames|sfSchedulingJankyFrames)" | head -9
    echo "-- frame launcher (Recents)"
    c dumpsys gfxinfo $L | grep -E "Total frames|Janky frames:|90th percentile|99th percentile|Number Slow (UI|issue)"
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
}

BLUR0=$(c wm disable-blur)
echo "Uji A/B Recents (sekitar 40 detik). Urutannya:"
echo " 1. Pastikan Recents berisi 3-4 aplikasi. Dalam 5 detik pindah ke layar utama."
echo " 2. Getar 1x: buka Recents, geser kartu kiri-kanan, tutup, buka lagi, terus"
echo "    sampai getar 2x (blur NYALA)."
echo " 3. Tunggu getar 1x lagi: ulangi gerakan yang sama sampai getar 2x (blur MATI)."
echo " 4. Kembali ke sini dan tunggu tulisan selesai."
sleep 5

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "lib QoS tambalan: $(grep -q " /vendor/lib64/libdisplayqos.so " /proc/1/mountinfo && echo aktif || echo tidak aktif)"
echo "== GPU"
echo "model: $(r $G/gpu_model)  governor: $(r $G/devfreq/governor)"
echo "frekuensi tersedia: $(r $G/devfreq/available_frequencies)"
echo "devfreq min/maks: $(r $G/devfreq/min_freq) / $(r $G/devfreq/max_freq)"
echo "max_gpuclk: $(r $G/max_gpuclk)  min/maks MHz: $(r $G/min_clock_mhz) / $(r $G/max_clock_mhz)"
echo "pwrlevel default/thermal/min/max: $(r $G/default_pwrlevel) / $(r $G/thermal_pwrlevel) / $(r $G/min_pwrlevel) / $(r $G/max_pwrlevel)"
echo "suhu GPU: $(r $G/temp)  idle_timer: $(r $G/idle_timer)  force_clk_on: $(r $G/force_clk_on)"
echo "== DDR/LLCC: ${DDR:-tidak ketemu} | ${LLCC:-tidak ketemu}"
[ -n "$DDR" ] && echo "DDR tersedia: $(r ${DDR%/cur_freq}/available_frequencies)$(r ${DDR%/cur_freq}/freq_table)"
echo "devfreq: $(ls /sys/class/devfreq 2>/dev/null | tr '\n' ' ')"
echo "== RenderEngine SurfaceFlinger"
c dumpsys SurfaceFlinger | grep -iE "RenderEngine|renderengine|Skia|GLES|Vulkan" | head -6 | cut -c1-160
echo "debug.renderengine.backend=$(getprop debug.renderengine.backend)"
echo
echo "== FASE A: Recents, blur NYALA"
c wm disable-blur 0 >/dev/null
phase
} > "$O" 2>&1

sleep 3
{
echo
echo "== FASE B: Recents, blur MATI"
c wm disable-blur 1 >/dev/null
phase
} >> "$O" 2>&1

case "$BLUR0" in
    *"Blur enabled: true"*) c wm disable-blur 0 >/dev/null ;;
    *) c wm disable-blur 1 >/dev/null ;;
esac
echo "== dikembalikan: blur $(c wm disable-blur | tr '\n' ' ')" >> "$O"
rm -f "$S" "$RUN"
echo "selesai: $O"
