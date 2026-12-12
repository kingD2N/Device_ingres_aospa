#!/system/bin/sh
# Kroscek profil thermal Ingres Parts saat main game. Hanya membaca, tidak mengubah apa pun.
# Jalankan sebagai root (terminal MT Manager, setelah su). Skrip berjalan di latar 90 detik:
# setelah perintah dijalankan, langsung buka game yang ada di daftar Ingres Parts dan main biasa.
# Hasil: /sdcard/Download/cekthermal.txt (kirim file ini).

O=/sdcard/Download/cekthermal.txt
P=org.ingres.parts
DUR=${DUR:-90}
STEP=3

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi

rd() { cat "$1" 2>/dev/null | head -c 40 | tr -d '\n'; }
# Angka dari node dibagi pembagi; node kosong/tidak terbaca = 0.
div() { v=$(rd "$1" | tr -dc 0-9-); echo $(( ${v:-0} / $2 )); }

# Zona suhu CPU (dibaca sekali): ambil zona bertipe cpu-*; suhu tertinggi = suhu CPU.
CPUZ=""
for z in /sys/class/thermal/thermal_zone*; do
    case "$(rd $z/type)" in cpu-*|cpuss-*) CPUZ="$CPUZ $z/temp";; esac
done
GPUMAX=/sys/class/kgsl/kgsl-3d0/max_gpuclk
[ -f $GPUMAX ] || GPUMAX=/sys/class/kgsl/kgsl-3d0/devfreq/max_freq

sample() {
    top=$(dumpsys activity activities 2>/dev/null | grep -m1 -E 'topResumedActivity|mResumedActivity' | grep -o '[a-zA-Z0-9_.]*/[a-zA-Z0-9_.$]*' | head -1)
    caps=""
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
        caps="$caps ${p##*policy}:$(div $p/scaling_max_freq 1000)/$(div $p/scaling_cur_freq 1000)"
    done
    t=0
    for f in $CPUZ; do v=$(rd $f); [ -n "$v" ] && [ "$v" -gt "$t" ] 2>/dev/null && t=$v; done
    echo "$(date +%H:%M:%S) prop=$(getprop sys.ingres.parts.sconfig) node=$(rd /sys/devices/virtual/thermal/thermal_message/sconfig) | CPU maks/kini MHz:$caps | GPU maks $(div $GPUMAX 1000000) MHz | CPU $((t / 1000))C bat $(div /sys/class/power_supply/battery/temp 10)C | ${top%%/*}"
}

run() {
    echo "Kroscek thermal Ingres Parts - $(date '+%d-%m-%Y %H:%M:%S')"
    echo "ROM: $(getprop ro.build.display.id) | Ingres Parts: $(dumpsys package $P | grep -m1 versionName | sed 's/.*=//')"
    echo "Profil: 11=Hemat 0=Harian 20=Seimbang(bawaan) 13=Gaming 10=Performa"
    PX=/data/user_de/0/$P/shared_prefs/parts.xml
    echo "Setelan thermal/game:"
    grep -iE 'thermal|game|touch|games' "$PX" 2>/dev/null | sed 's/^ */    /' | head -20
    echo ""
    echo "== Sampel tiap ${STEP} detik selama ${DUR} detik =="
    n=0
    while [ $n -lt "$DUR" ]; do
        sample
        sleep $STEP
        n=$((n + STEP))
    done
    echo ""
    echo "== Log Ingres Parts (mode game) =="
    logcat -d -v time -s IngresParts 2>/dev/null | grep -E 'Mode game|thermal|sconfig' | tail -20
    echo ""
    echo "== Log thermal vendor (mi_thermald) =="
    logcat -d -v time 2>/dev/null | grep -iE 'mi_thermald|thermal-.*\.conf|sconfig' | tail -40
    echo ""
    echo "== Penulis sconfig lain (proses yang membuka node) =="
    for d in /proc/[0-9]*; do
        ls -l $d/fd 2>/dev/null | grep -q thermal_message && echo "    $(cat $d/cmdline 2>/dev/null | tr '\0' ' ')"
    done
    echo "Selesai."
}

if [ "$1" != "--latar" ]; then
    nohup sh "$0" --latar > /dev/null 2>&1 &
    echo "Kroscek thermal berjalan ${DUR} detik di latar."
    echo "SEKARANG buka game yang ada di daftar Ingres Parts dan main biasa."
    echo "Setelah ~${DUR} detik, kirim file: $O"
    exit 0
fi
run > "$O" 2>&1
