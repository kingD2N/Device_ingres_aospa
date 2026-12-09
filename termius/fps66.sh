#!/system/bin/sh
# Cek lag/FPS di HP ingres (ROM EvoX kernel 6.6): status CPU, GPU, thermal, audio
# spasial/Dolby, lalu rekam frekuensi dan frame selama 25 detik saat musik diputar
# dan Recent di-scroll. Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/fps66.sh"
# Hasil: /sdcard/Download/fps66.txt

O=/sdcard/Download/fps66.txt
G=/sys/class/kgsl/kgsl-3d0
C=/sys/devices/system/cpu/cpufreq

r() { cat "$1" 2>/dev/null; }

L=$(cmd package resolve-activity --brief -a android.intent.action.MAIN \
    -c android.intent.category.HOME 2>/dev/null | tail -1 | cut -d/ -f1)
case "$L" in *.*) ;; *) L=com.android.launcher3 ;; esac

{
echo "== versi"
getprop ro.build.date; getprop ro.build.fingerprint; uname -r
echo "launcher: $L"
echo "== baterai"
dumpsys battery | grep -iE "powered|level|temperature|status"
echo "== audio"
getprop | grep -iE "spatializer|dolby"
dumpsys audio | grep -i spatial | head -15
dumpsys media.audio_flinger | grep -iE "spatial|dap|dolby|effect chain" | head -20
echo "== cpu"
for p in $C/policy*; do
    echo "$p $(r $p/scaling_governor) min=$(r $p/scaling_min_freq) max=$(r $p/scaling_max_freq)"
done
echo "input_boost_freq: $(r /proc/sys/walt/input_boost/input_boost_freq)"
echo "input_boost_ms: $(r /proc/sys/walt/input_boost/input_boost_ms)"
echo "sched_upmigrate: $(r /proc/sys/walt/sched_upmigrate)"
echo "== gpu"
echo "governor=$(r $G/devfreq/governor) min=$(r $G/devfreq/min_freq) max=$(r $G/devfreq/max_freq) thermal_pwrlevel=$(r $G/thermal_pwrlevel)"
echo "freqs: $(r $G/gpu_available_frequencies)"
echo "== thermal"
for z in /sys/class/thermal/thermal_zone*; do
    echo "$(r $z/type) $(r $z/temp)"
done | grep -iE "^(cpu|gpu|skin|quiet|battery|xo|conn)" | head -40
for c in /sys/class/thermal/cooling_device*; do
    echo "$(r $c/type) $(r $c/cur_state)/$(r $c/max_state)"
done | grep -vE " 0/" | head -40
getprop | grep -i thermal | head -10
echo "== perf/power"
ps -A | grep -iE "perf|power|thermal"
logcat -d -b all | grep -i "ANDR-PERF" | grep -iE "fail|error|unable" | tail -15
} > "$O" 2>&1

dumpsys gfxinfo "$L" reset >/dev/null 2>&1
dumpsys gfxinfo com.android.systemui reset >/dev/null 2>&1

echo "Mulai 5 detik lagi: buka Recent dan geser kiri-kanan terus, musik tetap diputar."
sleep 5
echo "Merekam 25 detik..."

{
echo "== sampling (tiap 0,5 detik)"
i=0
while [ $i -lt 50 ]; do
    echo "t=$i c0=$(r $C/policy0/scaling_cur_freq) c4=$(r $C/policy4/scaling_cur_freq) c7=$(r $C/policy7/scaling_cur_freq) gpu=$(r $G/devfreq/cur_freq) busy=$(r $G/gpu_busy_percentage)"
    [ $i -eq 30 ] && top -H -b -n 1 -m 25
    sleep 0.5
    i=$((i + 1))
done
echo "== frame"
for p in "$L" com.android.systemui; do
    echo "-- $p"
    dumpsys gfxinfo "$p" | grep -E "Total frames|Janky|percentile|Number "
done
echo "== layar"
dumpsys SurfaceFlinger | grep -iE "refresh rate|activeMode|vsync" | head -20
dumpsys display | grep -iE "mActiveSfDisplayMode|refreshRate" | head -6
} >> "$O" 2>&1

echo "selesai: $O"
