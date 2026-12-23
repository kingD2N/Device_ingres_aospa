#!/system/bin/sh
# bypasscek3: uji bypass charging Ingres Parts setelah perbaikan 23/12/2026 (FCC 0 ditulis ulang
# langsung bila diabaikan charge pump). HANYA MEMBACA, tidak menulis apa pun.
# Pakai: matikan "hanya saat game" di Ingres Parts > Baterai > Bypass charging, colok charger,
# jalankan di MT Manager setelah su, lalu di Ingres Parts: Bypass NYALA (tunggu 15 dtk), MATI
# (15 dtk), NYALA lagi (30 dtk). Jangan cabut charger sampai notifikasi "Selesai" (~100 dtk).
# Hasil: /sdcard/Download/bypasscek3.txt

OUT=/sdcard/Download/bypasscek3.txt
B=/sys/class/power_supply/battery
Q=/sys/class/qcom-battery
U=/sys/class/power_supply/usb

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan su dulu."
    exit 1
fi

if [ "$1" != jalan ]; then
    nohup sh "$0" jalan >/dev/null 2>&1 &
    echo "Mulai ~100 detik. Sekarang buka Ingres Parts > Baterai:"
    echo "Bypass NYALA (15 dtk) > MATI (15 dtk) > NYALA lagi (30 dtk)."
    echo "Charger jangan dicabut sampai notifikasi Selesai. Hasil: $OUT"
    exit 0
fi

r() { cat "$1" 2>/dev/null | tr -d '\0' | head -c 40 | tr '\n' ' '; }

logcat -c 2>/dev/null
{
    echo "bypasscek3 $(date) | $(getprop ro.build.display.id) | kernel $(uname -r)"
    echo "--- sampel tiap 2 detik (cur negatif = baterai terisi)"
    i=0
    while [ $i -lt 50 ]; do
        echo "$(date +%T) cur=$(r $B/current_now) fcc=$(r $B/constant_charge_current) prop=$(getprop sys.ingres.parts.fcc) st=$(r $B/status) usbV=$(r $U/voltage_now) usbA=$(r $U/current_now) cap=$(r $B/capacity)"
        i=$((i + 1))
        sleep 2
    done
    echo
    echo "--- log Ingres Parts"
    logcat -d -b main,system | grep 'IngresParts' | tail -n 80
    echo
    echo "--- setelan bypass"
    grep -E 'bypass' /data/user_de/0/org.ingres.parts/shared_prefs/parts.xml 2>/dev/null
    echo "SELESAI $(date +%T)"
} > "$OUT" 2>&1
cmd notification post -t "Cek bypass" bypasscek3 "Selesai. Kirim Download/bypasscek3.txt" >/dev/null 2>&1
