#!/system/bin/sh
# Cek lanjutan lag ingres (EvoX kernel 6.6): asal batas CPU/GPU, governor, thermal,
# lapisan layar, lalu bandingkan frame SystemUI saat musik diputar vs dijeda
# (musik dijeda dan diputar lagi otomatis). Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/fps66b.sh"
# Hasil: /sdcard/Download/fps66b.txt

O=/sdcard/Download/fps66b.txt
G=/sys/class/kgsl/kgsl-3d0
C=/sys/devices/system/cpu/cpufreq
M=/sys/kernel/msm_performance/parameters
T=/sys/class/thermal/thermal_message

r() { cat "$1" 2>/dev/null; }

frames() {
    dumpsys gfxinfo com.android.systemui | grep -E "Total frames rendered|Janky frames:"
}

{
echo "== profil CPU/GPU per aplikasi (Ingres Parts)"
getprop | grep -i "ingres.perf"
echo "== cpu"
for p in $C/policy*; do
    echo "$p gov=$(r $p/scaling_governor) cpuinfo_max=$(r $p/cpuinfo_max_freq) max=$(r $p/scaling_max_freq) min=$(r $p/scaling_min_freq)"
    echo "   tersedia: $(r $p/scaling_available_governors)"
done
echo "msm_performance cpu_max_freq: $(r $M/cpu_max_freq)"
echo "msm_performance cpu_min_freq: $(r $M/cpu_min_freq)"
echo "== gpu"
echo "max_pwrlevel=$(r $G/max_pwrlevel) min_pwrlevel=$(r $G/min_pwrlevel) thermal_pwrlevel=$(r $G/thermal_pwrlevel) default_pwrlevel=$(r $G/default_pwrlevel) devfreq_max=$(r $G/devfreq/max_freq) devfreq_min=$(r $G/devfreq/min_freq)"
echo "== thermal xiaomi"
for f in sconfig cpu_limits board_sensor_temp balance_mode boost; do
    [ -e $T/$f ] && echo "$f: $(r $T/$f)"
done
getprop | grep -iE "thermal" | grep -viE "svc|boottime|debug_pid" | head -15
dumpsys thermalservice | head -25
echo "== post_boot"
logcat -d -b all | grep -iE "post_boot|scaling_governor|walt" | tail -15
echo "== lapisan layar"
dumpsys SurfaceFlinger --list | head -80
} > "$O" 2>&1

echo "Jangan sentuh HP sekitar 30 detik (biarkan di layar Home, musik tetap diputar)."
sleep 3

{
echo "== musik diputar, 10 detik tanpa sentuhan"
dumpsys gfxinfo com.android.systemui reset >/dev/null 2>&1
sleep 10
frames
top -H -b -n 1 -m 12
input keyevent 127
sleep 3
echo "== musik dijeda, 10 detik tanpa sentuhan"
dumpsys gfxinfo com.android.systemui reset >/dev/null 2>&1
sleep 10
frames
top -H -b -n 1 -m 12
input keyevent 126
} >> "$O" 2>&1

echo "selesai: $O"
