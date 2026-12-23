#!/system/bin/sh
# bypasscek: cek Bypass charging Ingres Parts (21/12/2026, uji di Lunaris). Hanya membaca.
# Pakai: colok charger, buka game, nyalakan ubin Bypass cas di Game Toolbox, lalu jalankan
# di MT Manager setelah su (boleh dari jendela mengambang / setelah kembali ke game).
# Hasil: /sdcard/Download/bypasscek.txt (sekitar 40 detik)

OUT=/sdcard/Download/bypasscek.txt
B=/sys/class/power_supply/battery
Q=/sys/class/qcom-battery

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan su dulu."
    exit 1
fi

if [ "$1" != jalan ]; then
    nohup sh "$0" jalan >/dev/null 2>&1 &
    echo "Mulai 40 detik. Kembali ke game sekarang (charger tetap dicolok)."
    echo "Hasil: $OUT"
    exit 0
fi

r() { cat "$1" 2>/dev/null || echo "-"; }

{
    echo "bypasscek $(date)"
    echo "rom: $(getprop ro.build.display.id) | A$(getprop ro.build.version.release) | kernel $(uname -r)"
    echo
    echo "--- properti Ingres Parts"
    getprop | grep -E 'sys\.ingres\.parts\.(fcc|input_suspend|night)'
    echo
    echo "--- setelan Ingres Parts (bypass)"
    grep -E 'bypass|hot_bypass|charge_mode|charge_limit|pending_fcc|game' \
        /data/user_de/0/org.ingres.parts/shared_prefs/parts.xml 2>/dev/null | head -n 40
    echo
    echo "--- node cas"
    for n in constant_charge_current constant_charge_current_max input_suspend status charge_type \
             health temp capacity voltage_now; do
        echo "battery/$n = $(r $B/$n)"
    done
    echo "qcom-battery/input_suspend = $(r $Q/input_suspend)"
    echo "usb/online = $(r /sys/class/power_supply/usb/online)  usb/type = $(r /sys/class/power_supply/usb/usb_type)"
    ls -lZ $B/constant_charge_current $Q/input_suspend 2>/dev/null
    echo
    echo "--- arus baterai tiap 5 detik (positif/negatif tergantung kernel)"
    i=0
    while [ $i -lt 8 ]; do
        echo "$(date +%T) current_now=$(r $B/current_now) fcc=$(r $B/constant_charge_current) status=$(r $B/status) cap=$(r $B/capacity)"
        i=$((i + 1))
        sleep 5
    done
    echo
    echo "--- game aktif menurut Ingres Parts"
    dumpsys activity services org.ingres.parts 2>/dev/null | cat | grep -i -E 'ServiceRecord|toolbox|overlay' | head -n 10
    echo
    echo "--- log Ingres Parts"
    logcat -d -b main,system | grep -i -E 'IngresParts' | grep -i -E 'bypass|fcc|cas|charge|game' | tail -n 80
    echo
    echo "--- SELinux ditolak (cas)"
    logcat -d -b all 2>/dev/null | grep -i 'avc' | grep -i -E 'constant_charge|input_suspend|power_supply|qcom-battery' | tail -n 20
    dmesg 2>/dev/null | grep -i 'avc' | grep -i -E 'constant_charge|input_suspend|power_supply' | tail -n 10
} > "$OUT" 2>&1
