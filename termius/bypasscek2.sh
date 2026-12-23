#!/system/bin/sh
# bypasscek2: kenapa baterai terisi lagi saat bypass (FCC 0) padahal constant_charge_current
# tetap 0 (bypasscek 23/12/2026: diam 20 detik, lalu terisi -1,4 s/d -4 A).
# Mencatat node charger tiap 2 detik selama 90 detik. Satu-satunya yang ditulis: FCC 0 sekali lagi
# saat baterai terisi lagi (sama dengan yang dilakukan Ingres Parts), untuk melihat apakah itu
# menghentikan pengisian.
# Pakai: matikan dulu "hanya saat game" di Ingres Parts > Baterai > Bypass charging (supaya bypass
# tidak dilepas saat pindah aplikasi), nyalakan Bypass, colok charger, jalankan di MT Manager setelah
# su. Jangan cabut charger sampai notifikasi "Selesai". Hasil: /sdcard/Download/bypasscek2.txt

OUT=/sdcard/Download/bypasscek2.txt
B=/sys/class/power_supply/battery
Q=/sys/class/qcom-battery
U=/sys/class/power_supply/usb

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan su dulu."
    exit 1
fi

if [ "$1" != jalan ]; then
    nohup sh "$0" jalan >/dev/null 2>&1 &
    echo "Mulai sekitar 100 detik. Charger jangan dicabut, tunggu notifikasi Selesai."
    echo "Hasil: $OUT"
    exit 0
fi

r() { cat "$1" 2>/dev/null | tr -d '\0' | head -c 80 | tr '\n' ' '; }

{
    echo "bypasscek2 $(date) | kernel $(uname -r)"
    echo
    echo "--- power_supply"
    ls /sys/class/power_supply/
    echo
    echo "--- node qcom-battery (nilai pendek)"
    for f in $Q/*; do
        [ -f "$f" ] && [ -r "$f" ] || continue
        case "${f##*/}" in verify_digest|batt_sn|wls_*|wireless_*|pen_*|tx_*|rx_*) continue ;; esac
        echo "${f##*/} = $(r "$f")"
    done
    echo
    echo "--- node charge pump / charger lain"
    for d in /sys/class/power_supply/*; do
        case "${d##*/}" in battery|usb|bms|main|dc|wireless) continue ;; esac
        for f in "$d"/online "$d"/status "$d"/charging_enabled "$d"/input_suspend "$d"/current_now \
                 "$d"/constant_charge_current "$d"/constant_charge_current_max "$d"/charge_type; do
            [ -r "$f" ] && echo "${d##*/}/${f##*/} = $(r "$f")"
        done
    done
    echo
    echo "--- sampel tiap 2 detik"
    rewrote=0
    i=0
    while [ $i -lt 45 ]; do
        cur=$(cat $B/current_now 2>/dev/null)
        echo "$(date +%T) cur=$cur fcc=$(r $B/constant_charge_current) st=$(r $B/status) type=$(r $Q/real_type) pd=$(r $U/pd_active) volt_usb=$(r $U/voltage_now) cur_usb=$(r $U/current_now) cp=$(r $Q/cp_status) prop_fcc=$(getprop sys.ingres.parts.fcc)"
        if [ "$rewrote" = 0 ] && [ -n "$cur" ] && [ "$cur" -lt -500000 ] && [ "$(cat $B/constant_charge_current 2>/dev/null)" = 0 ]; then
            echo "$(date +%T) >> baterai terisi saat FCC 0: tulis FCC 0 lagi"
            echo 0 > $B/constant_charge_current
            rewrote=1
        fi
        i=$((i + 1))
        sleep 2
    done
    echo
    echo "--- log Ingres Parts"
    logcat -d -b main,system | grep 'IngresParts' | tail -n 60
    echo "--- ucsi"
    cat "/sys/class/power_supply/ucsi-source-psy-soc:qcom,pmic_glink:qcom,ucsi1/current_now" 2>/dev/null
    echo
    echo "--- log kernel charger"
    dmesg 2>/dev/null | grep -i -E 'fcc|charge_pump|cp_|pps|ln8000|bq25|smb|batt' | tail -n 60
} > "$OUT" 2>&1
echo "SELESAI $(date +%T)" >> "$OUT"
cmd notification post -t "Cek bypass" bypasscek "Selesai. Kirim Download/bypasscek2.txt" >/dev/null 2>&1
