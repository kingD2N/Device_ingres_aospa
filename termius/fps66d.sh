#!/system/bin/sh
# Cek lag ingres (EvoX kernel 6.6) setelah profil Ingres Parts kembali Default:
# apakah layar dirakit GPU (client composition) atau hardware layar, beban
# SurfaceFlinger, lalu frekuensi CPU/GPU dan frame saat Recent di-scroll.
# Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/fps66d.sh"
# Hasil: /sdcard/Download/fps66d.txt

O=/sdcard/Download/fps66d.txt
G=/sys/class/kgsl/kgsl-3d0
C=/sys/devices/system/cpu/cpufreq
T=/data/local/tmp/fps66d
mkdir -p $T

r() { cat "$1" 2>/dev/null; }

hwc_layers() {
    dumpsys SurfaceFlinger 2>/dev/null | awk '/HWC layers/ { n = 45 } n > 0 { print; n-- }'
}

L=$(cmd package resolve-activity --brief -a android.intent.action.MAIN \
    -c android.intent.category.HOME 2>/dev/null | tail -1 | cut -d/ -f1)
case "$L" in *.*) ;; *) L=com.android.launcher3 ;; esac

echo "Tahap 1: musik tetap DIPUTAR. Kembali ke Home sekarang dan jangan sentuh HP"
echo "sekitar 30 detik, lalu buka terminal ini lagi."
sleep 10

{
echo "== versi"
getprop ro.build.date; uname -r
echo "launcher: $L"
echo "== Ingres Parts"
getprop | grep "sys.ingres.perf"
echo "== cpu"
for p in $C/policy*; do
    echo "$p $(r $p/scaling_governor) min=$(r $p/scaling_min_freq) max=$(r $p/scaling_max_freq) hw=$(r $p/cpuinfo_max_freq)"
done
echo "== gpu"
echo "governor=$(r $G/devfreq/governor) min=$(r $G/devfreq/min_freq) max=$(r $G/devfreq/max_freq) thermal_pwrlevel=$(r $G/thermal_pwrlevel) idle_timer=$(r $G/idle_timer)"
for f in $G/devfreq/*; do
    [ -f "$f" ] || continue
    case "$f" in *trans_stat|*available*) continue ;; esac
    echo "$(basename $f)=$(r $f | head -1)"
done
echo "== Dynamic Island / lirik"
for k in status_bar_show_dynamic_island status_bar_dynamic_island_media_controls \
        status_bar_dynamic_island_lyrics; do
    echo "$k=$(settings get system $k)"
done
echo "status_bar_show_lyric=$(settings get secure status_bar_show_lyric)"
echo "== beban (Home, musik jalan)"
top -H -b -n 1 -m 40 | grep -iE "PID|surfaceflinger|composer|RenderEngine|systemui"
echo "== komposisi layar (Home, musik jalan)"
hwc_layers
} > "$O" 2>&1

dumpsys SurfaceFlinger > $T/sf.txt 2>&1
dumpsys -t 10 android.hardware.graphics.composer3.IComposer/default > $T/hwc.txt 2>&1

echo ""
echo "Tahap 1 selesai. Tekan Enter, lalu dalam 5 detik buka Recent dan geser"
echo "kiri-kanan terus sekitar 25 detik (musik tetap jalan). Setelah itu kembali"
echo "ke terminal ini sampai tertulis selesai."
read -r _

for p in com.android.launcher3 "$L" com.android.systemui; do
    dumpsys gfxinfo "$p" reset >/dev/null 2>&1
done
sleep 5
echo "Merekam 20 detik..."

{
echo "== sampling saat scroll Recent (tiap 0,5 detik; frekuensi/min)"
i=0
while [ $i -lt 40 ]; do
    echo "t=$i c0=$(r $C/policy0/scaling_cur_freq)/$(r $C/policy0/scaling_min_freq) c4=$(r $C/policy4/scaling_cur_freq)/$(r $C/policy4/scaling_min_freq) c7=$(r $C/policy7/scaling_cur_freq)/$(r $C/policy7/scaling_min_freq) gpu=$(r $G/devfreq/cur_freq) busy=$(r $G/gpu_busy_percentage) tpl=$(r $G/thermal_pwrlevel)"
    if [ $i -eq 16 ]; then
        top -H -b -n 1 -m 30
        echo "-- komposisi layar saat scroll"
        hwc_layers
    fi
    sleep 0.5
    i=$((i + 1))
done
echo "== frame"
for p in com.android.launcher3 "$L" com.android.systemui; do
    echo "-- $p"
    dumpsys gfxinfo "$p" | grep -E "Total frames|Janky frames|percentile|Number "
done
echo "== perf HAL"
logcat -d -b all | grep -iE "ANDR-PERF|perf-hal|PerfHal" \
    | grep -iE "fail|error|unable|not support|unsupport|invalid|no such" | tail -30
echo "== suhu"
for z in /sys/class/thermal/thermal_zone*; do
    echo "$(r $z/type) $(r $z/temp)"
done | grep -iE "^(cpu-1-|gpuss|skin|quiet|battery)" | head -16
echo "== dumpsys SurfaceFlinger (Home, lengkap)"
cat $T/sf.txt
echo "== dumpsys composer (Home)"
head -600 $T/hwc.txt
} >> "$O" 2>&1

rm -rf $T
echo "selesai: $O"
