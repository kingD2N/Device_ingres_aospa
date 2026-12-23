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

# settings/cmd dari proses latar harus lewat cat (keluaran ke /sdcard ditolak system_server).
g() { settings get global "$1" </dev/null 2>&1 | cat; }

note() { cmd notification post -t "Cek internet" netcek "$1" >/dev/null 2>&1; }

nets() {
    # Jaringan tersambung: WIFI/CELLULAR, ditandai * bila jaringan utama.
    dumpsys connectivity 2>/dev/null | cat | awk '
        /Active default network:/ && def == "" { def = $NF }
        /^ *NetworkAgentInfo *\{ *network *\{/ {
            id = ""; t = ""
            if (match($0, /network *\{[0-9]+\}/)) { id = substr($0, RSTART, RLENGTH); gsub(/[^0-9]/, "", id) }
            if ($0 ~ /Transports: WIFI/) t = "WIFI"
            else if ($0 ~ /Transports: CELLULAR/) t = "DATA"
            else if ($0 ~ /Transports: VPN/) t = "VPN"
            if (t != "" && !(id in seen)) { seen[id] = 1; printf "%s%s(%s) ", t, (id == def ? "*" : ""), id }
        }'
}

{
    echo "netcek $(date) | $(getprop ro.build.display.id)"
    echo "mobile_data_always_on=$(g mobile_data_always_on) network_avoid_bad_wifi=$(g network_avoid_bad_wifi) mobile_data=$(g mobile_data)"
    echo "--- contoh baris jaringan (untuk cek format)"
    dumpsys connectivity 2>/dev/null | cat | grep -E "Active default network|NetworkAgentInfo *\\{ *network" | head -n 4 | cut -c1-220
    echo "--- tiap 2 detik (* = jaringan utama)"
    i=0
    while [ $i -lt 40 ]; do
        [ $i = 9 ] && note "Sekarang MATIKAN Wi-Fi"
        [ $i = 24 ] && note "Sekarang NYALAKAN Wi-Fi lagi"
        p=$(ping -c 1 -W 1 1.1.1.1 2>/dev/null | grep -o 'time=[0-9.]* ms')
        echo "$(date +%T) wifi=$(g wifi_on) jaringan: $(nets) ping: ${p:-GAGAL}"
        i=$((i + 1))
        sleep 1
    done
    echo "SELESAI $(date +%T)"
} > "$OUT" 2>&1
note "Selesai. Kirim Download/netcek.txt"
