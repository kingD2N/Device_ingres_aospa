#!/system/bin/sh
# Rekam kecerahan layar yang loncat-loncat (ROM ingres, terutama RROS). Hanya membaca,
# tidak mengubah apa pun. Jalankan SAAT kecerahan sedang loncat-loncat, sebelum reboot
# (setelah reboot gejalanya hilang). Terminal MT Manager, setelah su:
#   sh /sdcard/Download/cerah.sh          (rekam 40 detik)
#   sh /sdcard/Download/cerah.sh 90       (rekam 90 detik)
# Selama merekam, pakai HP seperti biasa dan jangan kunci layar.
# Hasil: /sdcard/Download/cerah_log.txt
#
# Yang direkam tiap 0,25 detik (dicatat hanya saat berubah):
#   bl        nilai backlight panel (kecerahan yang benar-benar dikirim ke layar)
#   mode      1 = kecerahan otomatis, 0 = manual (Ingres Parts bisa menggantinya saat game)
#   thermal   status thermal Android (0 normal ... 6 shutdown)
#   pendingin cur/max cooling device thermal milik backlight: kalau > 0, thermal kernel
#             sedang membatasi kecerahan langsung di panel
#   bat, cpu  suhu baterai dan cpu_therm
# Setelah itu: riwayat BrightnessEvent sistem (lux, alasan, HBM, batas thermal), sensor
# cahaya, setelan, Ingres Parts, dan logcat terkait kecerahan.

O=/sdcard/Download/cerah_log.txt
DUR=${1:-40}

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check display 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (display) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

c() { "$@" </dev/null 2>&1 | cat; }

BL=/sys/class/backlight/panel0-backlight
[ -r "$BL/brightness" ] || BL=$(ls -d /sys/class/backlight/* 2>/dev/null | head -n1)

# Cooling device thermal milik layar (thermal bisa membatasi backlight langsung di kernel).
CD=""
for d in /sys/class/thermal/cooling_device*; do
    case "$(cat "$d/type" 2>/dev/null)" in
        *backlight*|*display*|*panel*|*lcd*) CD="$CD $d" ;;
    esac
done
CZ=""
for z in /sys/class/thermal/thermal_zone*; do
    if [ "$(cat "$z/type" 2>/dev/null)" = cpu_therm ]; then CZ=$z; break; fi
done

cdstate() {
    s=""
    for d in $CD; do s="$s$(cat "$d/cur_state" 2>/dev/null)/$(cat "$d/max_state" 2>/dev/null) "; done
    echo "${s:--}" | sed 's/ $//'
}
tstat() { c dumpsys thermalservice | grep -m1 'Thermal Status' | grep -o '[0-9]*$'; }
up() { cut -d' ' -f1 /proc/uptime; }
upi() { cut -d. -f1 /proc/uptime; }

{
    echo "== cerah.sh $(date '+%d/%m/%Y %H:%M:%S')"
    echo "ROM: $(getprop ro.build.display.id) | $(getprop ro.build.flavor)"
    echo "kernel: $(uname -r) | uptime: $(up) detik"
    echo "backlight: $BL (max $(cat "$BL/max_brightness" 2>/dev/null))"
    for d in $CD; do echo "pendingin layar: $(basename "$d") = $(cat "$d/type")"; done
    [ -n "$CD" ] || echo "pendingin layar: tidak ditemukan"
    echo
    echo "== Rekaman $DUR detik (hanya saat berubah)"
} > "$O"

echo "Merekam $DUR detik. Pakai HP seperti biasa sampai selesai, jangan kunci layar..."
end=$(( $(upi) + DUR ))
last=""; changes=0; slow=-1
mode=""; ts=""; cd=""; bt=""; ct=""
while [ "$(upi)" -lt "$end" ]; do
    b=$(cat "$BL/brightness" 2>/dev/null)
    now=$(upi)
    if [ "$now" != "$slow" ]; then
        slow=$now
        mode=$(c settings get system screen_brightness_mode)
        ts=$(tstat)
        cd=$(cdstate)
        bt=$(cat /sys/class/power_supply/battery/temp 2>/dev/null)
        ct=""; [ -n "$CZ" ] && ct=$(cat "$CZ/temp" 2>/dev/null)
    fi
    cur="$b|$mode|$ts|$cd"
    if [ "$cur" != "$last" ]; then
        echo "$(up) $(date +%H:%M:%S) bl=$b mode=$mode thermal=$ts pendingin=$cd bat=$bt cpu=$ct" >> "$O"
        [ -n "$last" ] && changes=$((changes + 1))
        last=$cur
    fi
    sleep 0.25
done

echo "Mengumpulkan data sistem..."
{
    echo
    echo "== dumpsys display"
    c dumpsys display
    echo
    echo "== Sensor cahaya"
    c dumpsys sensorservice | grep -i -B1 -A12 'light' | head -n 300
    echo
    echo "== Thermal"
    c dumpsys thermalservice | head -n 80
    echo "-- cooling device"
    for d in /sys/class/thermal/cooling_device*; do
        echo "$(basename "$d") $(cat "$d/type" 2>/dev/null) $(cat "$d/cur_state" 2>/dev/null)/$(cat "$d/max_state" 2>/dev/null)"
    done
    echo
    echo "== Setelan"
    c settings list system | grep -i -E 'bright|dim'
    c settings list secure | grep -i -E 'bright|dim|night_display|reduce_bright|even_dimmer'
    echo
    echo "== Ingres Parts"
    for f in /data/user_de/0/org.ingres.parts/shared_prefs/*.xml /data/data/org.ingres.parts/shared_prefs/*.xml; do
        [ -f "$f" ] && { echo "-- $f"; cat "$f"; }
    done
    echo
    echo "== Logcat"
    logcat -d -b main,system,events -v time 2>/dev/null \
        | grep -i -E 'brightness|AutomaticBrightness|DisplayPowerController|HighBrightness|BrightnessClamper|BrightnessThrottl|LightSensor|IngresParts|thermal' \
        | tail -n 500
} >> "$O" 2>&1

ev=$(grep 'BrightnessEvent' "$O")
bls=$(grep -o ' bl=[0-9]*' "$O" | cut -d= -f2 | sort -n | uniq)
echo
echo "== Ringkasan (lengkapnya di $O)"
echo "Perubahan selama rekaman  : $changes kali"
echo "Backlight                 : $(echo "$bls" | head -n1) sampai $(echo "$bls" | tail -n1) ($(echo "$bls" | grep -c .) nilai berbeda)"
echo "Mode otomatis (1=otomatis): $(grep -o ' mode=[0-9]*' "$O" | cut -d= -f2 | sort -u | tr '\n' ' ')"
echo "Status thermal            : $(grep -o ' thermal=[0-9]*' "$O" | cut -d= -f2 | sort -u | tr '\n' ' ')"
echo "Pendingin layar (cur/max) : $(grep -o ' pendingin=[^ ]*' "$O" | cut -d= -f2 | sort -u | tr '\n' ' ')"
if [ -n "$ev" ]; then
    lux=$(echo "$ev" | grep -o ' lux=[0-9.]*' | cut -d= -f2 | sort -n)
    echo "Riwayat kecerahan sistem  : $(echo "$ev" | grep -c .) kejadian"
    echo "Lux sensor                : $(echo "$lux" | head -n1) sampai $(echo "$lux" | tail -n1)"
    echo "Alasan terbanyak          :"
    echo "$ev" | grep -o 'reason=[^,]*' | sort | uniq -c | sort -rn | head -n5
    echo "Mode HBM                  : $(echo "$ev" | grep -o 'hbmMode=[a-z_]*' | cut -d= -f2 | sort -u | tr '\n' ' ')"
    echo "Batas thermal (thrmMax)   : $(echo "$ev" | grep -o 'thrmMax=[0-9.]*' | cut -d= -f2 | sort -u | tr '\n' ' ')"
else
    echo "Riwayat kecerahan sistem  : tidak ada di dumpsys display"
fi
echo
echo "Kirim screenshot ringkasan ini dan file cerah_log.txt di folder Download."
