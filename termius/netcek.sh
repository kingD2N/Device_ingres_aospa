#!/system/bin/sh
# netcek: uji sakelar Ingres Parts > Alat > Jaringan > Wi-Fi + Data seluler (23/12/2026).
# HANYA MEMBACA. Tiap 2 detik selama ~80 detik: jaringan utama, apakah data seluler tetap
# tersambung saat Wi-Fi aktif, dan ping ke 1.1.1.1 (putus = "GAGAL").
# Pakai: sakelar Wi-Fi + Data seluler NYALA, Wi-Fi dan data seluler nyala. Jalankan di MT Manager
# setelah su. Detik ~20: MATIKAN Wi-Fi. Detik ~50: NYALAKAN Wi-Fi lagi. Tunggu notifikasi Selesai.
# Hasil: /sdcard/Download/netcek.txt

OUT=/sdcard/Download/netcek.txt

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan su dulu."
    exit 1
fi

if [ "$1" != jalan ]; then
    nohup sh "$0" jalan >/dev/null 2>&1 &
    echo "Mulai ~80 detik. Ikuti notifikasi 'Cek internet':"
    echo "detik ~20 matikan Wi-Fi, detik ~50 nyalakan Wi-Fi lagi."
    echo "Hasil: $OUT"
    exit 0
fi

note() { cmd notification post -t "Cek internet" netcek "$1" >/dev/null 2>&1; }

nets() {
    # Jaringan tersambung: WIFI/CELLULAR, ditandai * bila jaringan utama.
    dumpsys connectivity 2>/dev/null | cat | awk '
        /^  Active default network:/ { def = $4 }
        /^    NetworkAgentInfo\{/ {
            id = ""; t = ""
            if (match($0, /network\{[0-9]+\}/)) id = substr($0, RSTART + 8, RLENGTH - 9)
            if ($0 ~ /Transports: WIFI/) t = "WIFI"
            else if ($0 ~ /Transports: CELLULAR/) t = "DATA"
            else if ($0 ~ /Transports: VPN/) t = "VPN"
            if (t != "" && $0 ~ /CONNECTED/) printf "%s%s(%s) ", t, (id == def ? "*" : ""), id
        }'
}

{
    echo "netcek $(date) | $(getprop ro.build.display.id)"
    echo "mobile_data_always_on=$(settings get global mobile_data_always_on) network_avoid_bad_wifi=$(settings get global network_avoid_bad_wifi) mobile_data=$(settings get global mobile_data)"
    echo "--- tiap 2 detik (* = jaringan utama)"
    i=0
    while [ $i -lt 40 ]; do
        [ $i = 9 ] && note "Sekarang MATIKAN Wi-Fi"
        [ $i = 24 ] && note "Sekarang NYALAKAN Wi-Fi lagi"
        p=$(ping -c 1 -W 1 1.1.1.1 2>/dev/null | grep -o 'time=[0-9.]* ms')
        echo "$(date +%T) wifi=$(settings get global wifi_on) jaringan: $(nets) ping: ${p:-GAGAL}"
        i=$((i + 1))
        sleep 1
    done
    echo "SELESAI $(date +%T)"
} > "$OUT" 2>&1
note "Selesai. Kirim Download/netcek.txt"
