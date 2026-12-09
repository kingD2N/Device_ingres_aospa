#!/system/bin/sh
# Kernel 6.6 (EvoX), lanjutan fps66p: saat Recents dengan blur nyala GPU sibuk 62-71% tapi
# clock GPU tertahan di 220-350 MHz (maks 818 MHz), sementara DDR naik sampai maks. Frame
# tersendat 27%, RenderEngine 7,8 ms/frame. Uji: blur NYALA di semua fase, clock minimum GPU
# dinaikkan lewat min_pwrlevel kgsl: A = bawaan, B = min 545 MHz, C = min 818 MHz.
# Kalau B/C mulus, masalahnya ada di pengatur clock GPU (governor msm-adreno-tz) kernel 6.6.
# min_pwrlevel dikembalikan di akhir (juga bila skrip dihentikan); hilang juga setelah reboot.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66q.sh
# Hasil: /sdcard/Download/fps66q.txt

O=/sdcard/Download/fps66q.txt
L=com.android.launcher3
G=/sys/class/kgsl/kgsl-3d0
RUN=/data/local/tmp/fps66q.run
S=/data/local/tmp/fps66q.smp

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check window 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (window) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi
if [ ! -w $G/min_pwrlevel ]; then
    echo "$G/min_pwrlevel tidak bisa ditulis."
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

MIN0=$(cat $G/min_pwrlevel)
BLUR0=$(c wm disable-blur)
pulihkan() {
    echo "$MIN0" > $G/min_pwrlevel 2>/dev/null
    case "$BLUR0" in
        *"Blur enabled: false"*) c wm disable-blur 1 >/dev/null ;;
        *) c wm disable-blur 0 >/dev/null ;;
    esac
    rm -f "$RUN"
}
trap 'pulihkan; exit 1' INT TERM HUP

echo "Uji 3 fase Recents dengan blur NYALA (sekitar 1 menit). Urutannya:"
echo " 1. Pastikan Recents berisi 3-4 aplikasi. Dalam 5 detik pindah ke layar utama."
echo " 2. Setiap getar 1x: buka Recents, geser kartu kiri-kanan, tutup, buka lagi,"
echo "    terus sampai getar 2x. Ini diulang 3 kali (3 fase), jeda 3 detik di antaranya."
echo " 3. Setelah fase ke-3 kembali ke sini dan tunggu tulisan selesai."
sleep 5

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "lib QoS tambalan: $(grep -q " /vendor/lib64/libdisplayqos.so " /proc/1/mountinfo && echo aktif || echo tidak aktif)"
echo "== GPU: $(r $G/gpu_model), governor $(r $G/devfreq/governor), min_pwrlevel awal $MIN0, max_pwrlevel $(r $G/max_pwrlevel)"
echo "-- isi folder devfreq GPU"
for f in $G/devfreq/*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in trans_stat|available_*|uevent) continue ;; esac
    echo "${f##*/}=$(r $f)"
done
echo "-- trans_stat (ringkas)"
head -16 $G/devfreq/trans_stat 2>/dev/null | cut -c1-200
echo "-- dmesg kgsl / adreno / tz"
dmesg 2>/dev/null | grep -iE "msm_adreno_tz|adreno-tz|tz_init|kgsl.*(err|fail|warn)|adreno.*(err|fail)|gmu.*(err|fail|timeout)|dcvs" | tail -20 | cut -c1-200
c wm disable-blur 0 >/dev/null
echo
echo "== FASE A: blur nyala, clock GPU bawaan (min_pwrlevel $MIN0)"
phase
} > "$O" 2>&1

sleep 3
echo 5 > $G/min_pwrlevel
{
echo
echo "== FASE B: blur nyala, min_pwrlevel 5 (min $(r $G/devfreq/min_freq))"
phase
} >> "$O" 2>&1

sleep 3
echo 0 > $G/min_pwrlevel
{
echo
echo "== FASE C: blur nyala, min_pwrlevel 0 (min $(r $G/devfreq/min_freq))"
phase
} >> "$O" 2>&1

pulihkan
trap - INT TERM HUP
echo "== dikembalikan: min_pwrlevel $(r $G/min_pwrlevel), blur $(c wm disable-blur | tr '\n' ' ')" >> "$O"
rm -f "$S"
echo "selesai: $O"
