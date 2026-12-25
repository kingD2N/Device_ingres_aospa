#!/system/bin/sh
# Cek kecerahan otomatis (dinamis) yang tidak berfungsi. Hanya membaca: tidak mengubah setelan dan
# tidak menghapus berkas. Nama aplikasi tidak ikut dicatat.
#
# Jalankan di terminal MT Manager setelah `su`, lalu ikuti petunjuk di layar (sekitar 30 detik).
# Hasil: Download/cerah-cek.txt
F=/sdcard/Download/cerah-cek.txt
T=/data/local/tmp/cerah-cek.tmp

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi

s() { echo "$1 $2 = $(settings get "$1" "$2" 2>&1 | cat)"; }
bl() { for b in /sys/class/backlight/*/brightness; do [ -r "$b" ] && cat "$b" && return; done; echo "?"; }
layar() { dumpsys display 2>/dev/null | cat; }
nilai() { grep -m1 "^ *$1=" "$T" | sed 's/^ *//' | cut -c1-90; }

contoh() {   # $1 = keterangan, $2 = jumlah contoh (tiap 2 detik)
    n=0
    while [ $n -lt "$2" ]; do
        layar > "$T"
        echo "$(date +%H:%M:%S) $1 | $(nilai mLightSensorEnabled) | $(nilai mAmbientLux) | $(nilai mLastObservedLux) | $(nilai mScreenAutoBrightness) | $(nilai mCurrentScreenBrightnessSetting) | $(nilai mBrightnessReason) | lampu latar=$(bl)"
        n=$((n + 1)); sleep 2
    done
}

mkdir -p /sdcard/Download
{
    echo "######## ROM"
    getprop ro.build.display.id; getprop ro.build.version.incremental; getprop ro.build.version.release
    uname -r; uptime
    echo; echo "######## SETELAN"
    s system screen_brightness_mode; s system screen_brightness; s system screen_brightness_float
    s system screen_auto_brightness_adj
    s secure sleep_mode_enabled; s secure sleep_mode_auto_mode; s secure sleep_mode_auto_active
    s secure sleep_mode_sensors_toggle; s global sleep_mode_saved_state
    s secure reduce_bright_colors_activated; s global low_power; s global sensor_block
    echo; echo "######## INGRES PARTS (kunci kecerahan saat game)"
    grep -iE 'bright' /data/user_de/0/org.ingres.parts/shared_prefs/parts.xml 2>/dev/null
    echo; echo "######## PRIVASI SENSOR"
    dumpsys sensor_privacy 2>&1 | cat | head -n 60
} > "$F" 2>&1

echo "1/2  Tutup bagian atas layar (dekat kamera depan) dengan tangan. Tahan..."
sleep 3
{ echo; echo "######## CONTOH"; contoh "ditutup" 5; } >> "$F" 2>&1
echo "2/2  Buka tangan, lalu dekatkan ke lampu atau senter. Tahan..."
sleep 3
contoh "terang" 6 >> "$F" 2>&1
echo "Menyusun hasil..."

{
    echo; echo "######## SENSOR CAHAYA"
    dumpsys sensorservice 2>&1 | cat > "$T"
    grep -iE 'light|^ *Mode ?:|operating mode|restricted|Sensor Privacy|active (sensors|connections)' "$T" | head -n 60
    echo "-- kejadian terakhir"
    awk 'tolower($0) ~ /light.*last [0-9]+ events/ {n=14} n>0 {print; n--}' "$T" | head -n 60
    echo "-- layanan sensor"
    getprop | grep -iE 'sensors?-hal|sensorservice|vendor\.sensors|init\.svc\..*sensor'
    echo; echo "######## PENGATUR KECERAHAN"
    layar > "$T"
    awk '/^Display Power Controller( Locked State| Configuration| Thread State)?:/ {f=1} /BrightnessTracker state/ {f=0} f' "$T" \
        | grep -viE 'packagename|appcategory' | head -n 900
    echo; echo "######## LOG"
    logcat -d -b main,system,crash 2>/dev/null \
        | grep -iE 'AutomaticBrightness|DisplayPowerController|BrightnessMapp|SensorService|SensorsHal|sensors-hal|sns_|lightsensor|avc: *denied.*sensor' \
        | tail -n 250
    dmesg 2>/dev/null | grep -iE 'backlight|bl_|sensor|ssc|slpi|adsp' | tail -n 80
    echo; echo "######## AKHIR"
} >> "$F" 2>&1
: > "$T"
echo; echo "SELESAI. Kirim berkas ini: Download/cerah-cek.txt"
