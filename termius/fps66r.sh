#!/system/bin/sh
# Kernel 6.6 (EvoX), lanjutan fps66q: clock GPU lebih tinggi membantu (min 818 MHz: 25% -> 9%
# frame tersendat) tapi blur tetap berat. EvoX memakai blur KawaseDualFilterV2; EvoX juga punya
# "kawase_darkmoon", filter ringan untuk GPU lemah (debug.renderengine.blur_algorithm).
# Uji SEMENTARA (debug.* hilang setelah reboot):
#   jalan ke-1: set blur kawase_darkmoon lalu mulai ulang SurfaceFlinger (tampilan restart,
#               terminal tertutup).
#   jalan ke-2: (perintah yang sama) Recents blur nyala: A = governor bawaan,
#               B = governor lebih agresif (mod_percent 250). mod_percent dikembalikan ke awal.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66r.sh
# Hasil: /sdcard/Download/fps66r.txt

O=/sdcard/Download/fps66r.txt
L=com.android.launcher3
G=/sys/class/kgsl/kgsl-3d0
RUN=/data/local/tmp/fps66r.run
S=/data/local/tmp/fps66r.smp
P=debug.renderengine.blur_algorithm
PID0=/data/local/tmp/fps66r.sfpid
MOD=$G/devfreq/mod_percent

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

SF=$(pidof surfaceflinger)
if [ "$(getprop $P)" != kawase_darkmoon ] || [ ! -f "$PID0" ] || [ "$(cat "$PID0")" = "$SF" ]; then
    ###################################################################### jalan ke-1
    echo "$SF" > "$PID0"
    setprop $P kawase_darkmoon
    echo "Blur diatur ke kawase_darkmoon (sementara, sampai reboot)."
    echo
    echo "Sekarang SurfaceFlinger dimulai ulang: layar hitam beberapa detik lalu tampil"
    echo "lagi seperti baru menyala, dan terminal ini ikut tertutup. Itu normal."
    echo "Setelah layar kembali: buka MT Manager, terminal, ketik su, lalu jalankan"
    echo "perintah yang SAMA lagi untuk jalan ke-2 (pengukuran)."
    echo
    echo "Mulai ulang dalam 10 detik..."
    sleep 10
    sync
    setprop ctl.restart surfaceflinger
    sleep 3
    [ "$(pidof surfaceflinger)" = "$SF" ] && kill "$SF"
    exit 0
fi

###################################################################### jalan ke-2
MOD0=$(cat $MOD 2>/dev/null)
BLUR0=$(c wm disable-blur)
pulihkan() {
    [ -n "$MOD0" ] && echo "$MOD0" > $MOD 2>/dev/null
    case "$BLUR0" in
        *"Blur enabled: false"*) c wm disable-blur 1 >/dev/null ;;
        *) c wm disable-blur 0 >/dev/null ;;
    esac
    rm -f "$RUN"
}
trap 'pulihkan; exit 1' INT TERM HUP

echo "Blur kawase_darkmoon aktif. Uji 2 fase Recents dengan blur NYALA (sekitar 40 detik):"
echo " 1. Pastikan Recents berisi 3-4 aplikasi. Dalam 5 detik pindah ke layar utama."
echo " 2. Setiap getar 1x: buka Recents, geser kartu kiri-kanan, tutup, buka lagi,"
echo "    terus sampai getar 2x. Diulang 2 kali, jeda 3 detik di antaranya."
echo " 3. Setelah fase ke-2 kembali ke sini dan tunggu tulisan selesai."
sleep 5

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "lib QoS tambalan: $(grep -q " /vendor/lib64/libdisplayqos.so " /proc/1/mountinfo && echo aktif || echo tidak aktif)"
echo "$P=$(getprop $P)  ro.evolution.glass_low_end=$(getprop ro.evolution.glass_low_end)"
echo "SurfaceFlinger pid $(cat "$PID0") -> $SF, jalan sejak $(ps -o ETIME= -p "$SF" 2>/dev/null | tr -d ' ')"
echo "mod_percent awal: $MOD0"
c wm disable-blur 0 >/dev/null
echo
echo "== FASE A: blur kawase_darkmoon, governor bawaan (mod_percent $MOD0)"
phase
} > "$O" 2>&1

sleep 3
echo 250 > $MOD
{
echo
echo "== FASE B: blur kawase_darkmoon, mod_percent $(r $MOD)"
phase
} >> "$O" 2>&1

pulihkan
trap - INT TERM HUP
echo "== dikembalikan: mod_percent $(r $MOD), blur $(c wm disable-blur | tr '\n' ' ')" >> "$O"
echo "== blur kawase_darkmoon tetap aktif sampai HP di-reboot" >> "$O"
rm -f "$S"
echo "selesai: $O"
echo "Blur kawase_darkmoon tetap aktif sampai reboot (reboot = kembali ke blur bawaan EvoX)."
