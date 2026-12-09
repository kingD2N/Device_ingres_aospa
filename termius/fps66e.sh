#!/system/bin/sh
# Uji lag ingres (EvoX kernel 6.6): kenapa GPU tertahan di 220 MHz dan layar
# dirakit GPU. Scroll Recent tiga kali: (1) normal, (2) GPU minimal 545 MHz,
# (3) GPU minimal 545 MHz + blur jendela dimatikan. Semua dikembalikan di akhir.
# Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/fps66e.sh"
# Hasil: /sdcard/Download/fps66e.txt

O=/sdcard/Download/fps66e.txt
G=/sys/class/kgsl/kgsl-3d0
C=/sys/devices/system/cpu/cpufreq

r() { cat "$1" 2>/dev/null; }

# Perintah "cmd" (settings, wm) gagal kalau keluarannya file di /sdcard,
# jadi selalu lewat pipe dan stdin /dev/null.
c() { "$@" </dev/null 2>&1 | cat; }

OLD_MINPL=$(r $G/min_pwrlevel)
OLD_BLUR=$(c settings get global disable_window_blurs)
BLUR_OFF=0
restore() {
    [ -n "$OLD_MINPL" ] && echo "$OLD_MINPL" > $G/min_pwrlevel 2>/dev/null
    [ $BLUR_OFF -eq 1 ] && [ "$OLD_BLUR" != "1" ] && c wm disable-blur 0 >/dev/null
    BLUR_OFF=0
}
trap restore EXIT
trap 'restore; exit 1' INT TERM HUP

missed() {
    dumpsys SurfaceFlinger 2>/dev/null \
        | grep -E "Total missed frame count|HWC missed frame count|GPU missed frame count" | head -3
}

phase() {
    for p in com.android.launcher3 com.android.systemui; do
        dumpsys gfxinfo $p reset >/dev/null 2>&1
    done
    echo "-- sebelum"
    missed
    echo "min_pwrlevel=$(r $G/min_pwrlevel) blur: $(c wm disable-blur | tr '\n' ' ')"
    i=0
    while [ $i -lt 30 ]; do
        echo "t=$i gpu=$(r $G/devfreq/cur_freq) busy=$(r $G/gpu_busy_percentage) c0=$(r $C/policy0/scaling_cur_freq) c4=$(r $C/policy4/scaling_cur_freq) c7=$(r $C/policy7/scaling_cur_freq)"
        if [ $i -eq 14 ]; then
            top -H -b -n 1 -m 20 | grep -iE "PID|surfaceflinger|RenderEngine|composer|launcher3|systemui"
            echo "-- komposisi"
            dumpsys SurfaceFlinger 2>/dev/null \
                | awk '/HWC layers/ { n = 40 } n > 0 { print; n-- }' | grep -v "^---"
        fi
        sleep 0.5
        i=$((i + 1))
    done
    echo "-- sesudah"
    missed
    for p in com.android.launcher3 com.android.systemui; do
        echo "-- frame $p"
        dumpsys gfxinfo $p | grep -E "Total frames|Janky frames:|50th percentile|90th percentile|99th percentile"
    done
}

ask() {
    echo ""
    echo "$1"
    echo "Tekan Enter, lalu dalam 5 detik buka Recent dan geser kiri-kanan terus"
    echo "sekitar 20 detik. Setelah itu kembali ke terminal ini."
    read -r _
    sleep 5
    echo "Merekam 15 detik..."
}

{
echo "== versi"
getprop ro.build.date; uname -r
echo "== gpu kgsl"
for f in pwrscale num_pwrlevels default_pwrlevel min_pwrlevel max_pwrlevel \
        thermal_pwrlevel gpuclk max_gpuclk idle_timer force_clk_on force_bus_on \
        force_rail_on; do
    echo "$f=$(r $G/$f)"
done
echo "devfreq: gov=$(r $G/devfreq/governor) min=$(r $G/devfreq/min_freq) max=$(r $G/devfreq/max_freq)"
echo "gpu_clock_stats: $(r $G/gpu_clock_stats)"
echo "-- trans_stat awal"
r $G/devfreq/trans_stat | head -30
echo "== dmesg gpu"
dmesg 2>/dev/null | grep -iE "adreno|kgsl|msm_adreno_tz|tz_init|dcvs|gmu" | tail -40
echo "== blur"
getprop | grep -iE "blur"
echo "disable_window_blurs=$(c settings get global disable_window_blurs)"
echo "wm disable-blur: $(c wm disable-blur | tr '\n' ' ')"
echo "== Dynamic Island"
for k in status_bar_show_dynamic_island status_bar_dynamic_island_media_controls; do
    echo "$k=$(c settings get system $k)"
done
} > "$O" 2>&1

ask "Tahap 1 dari 3: kondisi normal. Musik tetap diputar."
{ echo "== tahap 1: normal"; phase; } >> "$O" 2>&1

echo 5 > $G/min_pwrlevel 2>/dev/null
ask "Tahap 2 dari 3: GPU ditahan minimal 545 MHz."
{ echo "== tahap 2: GPU minimal 545 MHz"; phase; } >> "$O" 2>&1

c wm disable-blur 1 >/dev/null && BLUR_OFF=1
ask "Tahap 3 dari 3: GPU minimal 545 MHz dan blur jendela dimatikan sementara."
{ echo "== tahap 3: GPU minimal 545 MHz + blur mati"; phase; } >> "$O" 2>&1

restore
{
echo "== setelah dikembalikan"
echo "min_pwrlevel=$(r $G/min_pwrlevel) blur: $(c wm disable-blur | tr '\n' ' ')"
echo "-- trans_stat akhir"
r $G/devfreq/trans_stat | head -30
} >> "$O" 2>&1

echo "selesai: $O (GPU dan blur sudah dikembalikan seperti semula)"
