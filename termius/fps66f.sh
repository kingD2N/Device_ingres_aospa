#!/system/bin/sh
# Uji lag ingres (EvoX kernel 6.6): kenapa HWC tidak pernah memakai hardware
# layar (semua lapisan dirakit GPU) dan kenapa blur terlalu berat. Scroll Recent
# dua kali dengan GPU normal: (1) blur nyala + log HWC detail, (2) blur mati.
# Blur dikembalikan seperti semula di akhir.
# Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/fps66f.sh"
# Hasil: /sdcard/Download/fps66f.txt

O=/sdcard/Download/fps66f.txt
G=/sys/class/kgsl/kgsl-3d0
C=/sys/devices/system/cpu/cpufreq

r() { cat "$1" 2>/dev/null; }

# Perintah "cmd" (settings, wm) gagal kalau keluarannya file di /sdcard,
# jadi selalu lewat pipe dan stdin /dev/null.
c() { "$@" </dev/null 2>&1 | cat; }

OLD_BLUR=$(c settings get global disable_window_blurs)
case "$OLD_BLUR" in 1) ;; *) OLD_BLUR=0 ;; esac
SDM_DEBUG=0
restore() {
    c wm disable-blur "$OLD_BLUR" >/dev/null
    [ $SDM_DEBUG -eq 1 ] && service call display.qservice 15 i32 0 i32 0 i32 0 >/dev/null 2>&1
    SDM_DEBUG=0
}
trap restore EXIT
trap 'restore; exit 1' INT TERM HUP

missed() {
    dumpsys SurfaceFlinger 2>/dev/null \
        | grep -E "Total missed frame count|GPU missed frame count" | head -2
}

# Di CPU mana thread SurfaceFlinger berjalan (0-3 kecil, 4-6 sedang, 7 besar).
sfthreads() {
    p=$(pidof surfaceflinger)
    for t in /proc/$p/task/*; do
        n=$(r $t/comm)
        case "$n" in surfaceflinger|RenderEngine|"RE Completion"|app|TimerDispatch) ;; *) continue ;; esac
        echo "$n: $(sed 's/^.*) //' $t/stat 2>/dev/null | awk '{print "cpu=" $37 " rtprio=" $38 " policy=" $39}')"
    done
}

phase() {
    for p in com.android.launcher3 com.android.systemui; do
        dumpsys gfxinfo $p reset >/dev/null 2>&1
    done
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    echo "-- sebelum"
    missed
    echo "blur: $(c wm disable-blur | tr '\n' ' ')"
    echo "cpuset surfaceflinger: $(r /proc/$(pidof surfaceflinger)/cpuset)"
    i=0
    while [ $i -lt 30 ]; do
        echo "t=$i gpu=$(r $G/devfreq/cur_freq) busy=$(r $G/gpu_busy_percentage) c0=$(r $C/policy0/scaling_cur_freq) c4=$(r $C/policy4/scaling_cur_freq) c7=$(r $C/policy7/scaling_cur_freq)"
        case $i in 6|14|22) sfthreads ;; esac
        if [ "$1" = debug ]; then
            if [ $i -eq 10 ] && service check display.qservice 2>/dev/null | grep -q found; then
                T0=$(date '+%m-%d %H:%M:%S.000')
                service call display.qservice 15 i32 0 i32 1 i32 1 >/dev/null 2>&1 && SDM_DEBUG=1
            fi
            if [ $i -eq 16 ] && [ $SDM_DEBUG -eq 1 ]; then
                service call display.qservice 15 i32 0 i32 0 i32 0 >/dev/null 2>&1
                SDM_DEBUG=0
            fi
        fi
        sleep 0.5
        i=$((i + 1))
    done
    echo "-- sesudah"
    missed
    echo "-- timestats"
    dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 2>/dev/null \
        | awk '/layerName/ { exit } { print }' | head -60
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    for p in com.android.launcher3 com.android.systemui; do
        echo "-- frame $p"
        dumpsys gfxinfo $p | grep -E "Total frames|Janky frames:|50th percentile|90th percentile|99th percentile"
    done
    if [ "$1" = debug ]; then
        echo "-- log HWC/SDM saat scroll"
        if [ -n "$T0" ]; then
            logcat -b all -d -T "$T0" 2>/dev/null \
                | grep -iE "SDM|HWC|hwcomposer|composer|Strategy|Resource|idle|fallback" | tail -400
        else
            echo "display.qservice tidak ada"
        fi
    fi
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
echo "== prop layar"
getprop | grep -E "vendor.display|debug.sf|renderengine|debug.hwui.renderer|hwui.use_vulkan"
echo "== service"
service list 2>/dev/null | grep -iE "qservice|display.config|composer"
echo "== peringatan HWC/SDM sejak boot"
logcat -b all -d 2>/dev/null | grep -E " [EWF] " \
    | grep -iE "SDM|HWC|hwcomposer|composer|DRM|sde" | tail -60
echo "== dmesg layar ($(dmesg 2>/dev/null | wc -l) baris)"
dmesg 2>/dev/null | grep -iE "sde|drm|dsi|mdss|msm_drm" | tail -60
} > "$O" 2>&1

c wm disable-blur 0 >/dev/null
ask "Tahap 1 dari 2: blur nyala, GPU normal. Musik tetap diputar."
{ echo "== tahap 1: blur nyala"; phase debug; } >> "$O" 2>&1

c wm disable-blur 1 >/dev/null
ask "Tahap 2 dari 2: blur mati sementara, GPU normal."
{ echo "== tahap 2: blur mati"; phase; } >> "$O" 2>&1

restore
echo "== setelah dikembalikan: $(c wm disable-blur | tr '\n' ' ')" >> "$O"

echo "selesai: $O (blur sudah dikembalikan seperti semula)"
