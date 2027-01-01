#!/system/bin/sh
# Uji kelancaran scroll di HP (MIX OS dan ROM lain yang berkaca), tanpa build.
#
# Di video layar sudah 120 Hz, tapi satu frame digambar lebih lama dari 8,3 ms: blur layar penuh
# dihitung ulang GPU di setiap frame, walau wallpaper di belakangnya diam. Yang dibandingkan:
#   A = bawaan
#   B = lapisan diam disimpan SurfaceFlinger (layer caching), blurnya cukup dihitung sekali
#   C = clock minimum GPU dinaikkan
#   D = B + C
# Semuanya dikembalikan di akhir (juga bila dihentikan), dan hilang setelah reboot.
# Layar digeser sendiri oleh skrip. Jalankan di MT Manager setelah su:
#   sh /sdcard/Download/fps-mix.sh
# Hasil: tabel di layar dan /sdcard/Download/fps-mix.txt

O=${FPS_OUT:-/sdcard/Download/fps-mix.txt}
T=${FPS_TMP:-/data/local/tmp}
G=${FPS_KGSL:-/sys/class/kgsl/kgsl-3d0}
RUN=$T/fps-mix.run
S=$T/fps-mix.smp
H=$T/fps-mix.hasil
TUNGGU=${FPS_TUNGGU:-12}
DETIK=${FPS_DETIK:-8}

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check SurfaceFlinger 2>/dev/null | grep -q ": found"; then
    echo "Layanan layar tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

c() { "$@" </dev/null 2>&1 | cat; }
isi() { v=$(head -n 1 "$1" 2>/dev/null | tr -d '\n'); echo -n "${v:--}"; }
getar() {
    n=$1
    while [ "$n" -gt 0 ]; do
        cmd vibrator_manager synced -f oneshot 200 </dev/null >/dev/null 2>&1
        sleep 0.5
        n=$((n - 1))
    done
}
simpan() {   # 1 = lapisan diam disimpan, 0 = tidak. Gagal bila ROM tidak punya fiturnya
    j=$(service call SurfaceFlinger 1040 i32 "$1" 2>&1 </dev/null)
    case "$j" in *Error*) return 1 ;; *Parcel*) return 0 ;; esac
    return 1
}

# Ukuran layar yang dipakai sekarang (Override size menang)
UK=$(c wm size | grep -oE '[0-9]+x[0-9]+' | tail -n 1)
W=${UK%x*}; L=${UK#*x}
case "$W$L" in ''|*[!0-9]*) W=1080; L=2400 ;; esac
X=$((W * 60 / 100)); Y1=$((L * 42 / 100)); Y2=$((L * 74 / 100))

# Clock minimum untuk uji C: yang paling dekat di atas 540 MHz
MIN0=$(isi $G/devfreq/min_freq)
NAIK=$(tr -s ' ' '\n' < $G/devfreq/available_frequencies 2>/dev/null | grep -E '^[0-9]+$' | sort -n \
    | awk '$1 >= 540000000 { print; exit }')
SIMPAN0=0
case "$(getprop debug.sf.enable_layer_caching)$(getprop ro.surface_flinger.enable_layer_caching)" in
    *1*|*true*) SIMPAN0=1 ;;
esac

contoh() {
    : > "$S"
    while [ -f "$RUN" ]; do
        echo "$(isi $G/devfreq/cur_freq) $(isi $G/gpu_busy_percentage | tr -d ' %')" >> "$S"
        sleep 0.25
    done
}
geser() {   # $1 = lama (detik). Tiga kali ke satu arah, tiga kali ke arah sebaliknya
    akhir=$(($(date +%s) + $1)); k=0
    while [ "$(date +%s)" -lt "$akhir" ]; do
        if [ $((k % 6)) -lt 3 ]; then a=$Y1; b=$Y2; else a=$Y2; b=$Y1; fi
        input swipe $X $a $X $b 120 </dev/null >/dev/null 2>&1
        sleep 0.5
        k=$((k + 1))
    done
}
# Dari histogram jarak antar frame: FPS selama layar bergerak (jeda di atas 60 ms tidak dihitung)
hitung() {
    awk -v nama="$1" -v smp="$S" '
        BEGIN { per = 1000 / 120 }
        /^displayConfigStats is as below/ { mode = 1; next }
        mode && /^[0-9]+fps = [0-9]+ms/ { split($0, q, /fps = |ms/); if (q[2] > hzw) { hzw = q[2]; hz = q[1] } next }
        mode { mode = 0; if (hz >= 30) per = 1000 / hz }
        /^presentToPresent histogram is as below/ && !sudah { ambil = 1; sudah = 1; next }
        ambil { ambil = 0
            for (i = 1; i <= NF; i++) { split($i, p, /ms=/); ms = p[1] + 0; n = p[2] + 0
                if (!n || ms > 60) continue
                v = int(ms / per + 0.5); if (v < 1) v = 1
                total += n; lama += n * v; if (v == 1) pas += n } }
        /^averageRenderEngineTiming = / && !rs { re = $3; rs = 1 }
        /^totalFrames = / && !ts { tf = $3; ts = 1 }
        /^clientCompositionFrames = / && !cs { cf = $3; cs = 1 }
        END {
            while ((getline b < smp) > 0) { split(b, g, " ")
                if (g[1] ~ /^[0-9]+$/) { f += g[1]; nf++ } if (g[2] ~ /^[0-9]+$/) { s += g[2]; ns++ } }
            if (!total) { printf "%-16s gerakan tidak terbaca\n", nama; exit }
            printf "%-16s %4d %5d%% %5d %5d%% %5.1f\n", nama, total / (lama * per) * 1000 + 0.5,
                pas * 100 / total, nf ? f / nf / 1000000 : 0, ns ? s / ns : 0, re
            printf "layar %s Hz, dirakit GPU %d%% frame\n", hz, tf ? cf * 100 / tf : 0 > "/dev/stderr"
        }' "$2"
}
fase() {   # $1 = nama
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    geser 2                                     # pemanasan: simpanan dan clock sudah terbentuk
    touch "$RUN"; contoh & anak=$!
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    geser "$DETIK"
    c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 > "$H"
    rm -f "$RUN"; wait $anak 2>/dev/null
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    hitung "$1" "$H" 2>"$H.2" | tee -a "$T/fps-mix.tabel"
    { echo; echo "== $1"; cat "$H.2"; sed -n '/^totalFrames/,/^renderEngineTiming histogram/p' "$H" | head -n 40
      echo "clock GPU (MHz: jumlah sampel): $(awk '$1 ~ /^[0-9]+$/ { n[int($1 / 1000000)]++ } END { for (k in n) printf "%s:%d ", k, n[k] }' "$S")"
    } >> "$O"
}
pulihkan() {
    rm -f "$RUN"
    simpan $SIMPAN0
    case "$MIN0" in ''|*[!0-9]*) ;; *) echo "$MIN0" > $G/devfreq/min_freq 2>/dev/null ;; esac
}
trap 'pulihkan; echo; echo "Dihentikan, semua setelan dikembalikan."; exit 1' INT TERM HUP

echo "UJI SCROLL (sekitar 1 menit)"
echo "1. Dalam $TUNGGU detik, buka aplikasi yang mau diuji (misalnya Claude di gelembung)."
echo "2. Saat HP bergetar 1x, letakkan. Layar akan bergeser sendiri, jangan disentuh."
echo "3. Saat bergetar 2x, kembali ke sini. Tabelnya sudah ada."
sleep "$TUNGGU"

rm -f "$T/fps-mix.tabel"
{
    echo "build: $(getprop ro.build.display.id) | MIX OS $(getprop ro.mixos.version) | kernel $(uname -r)"
    echo "GPU: $(isi $G/gpu_model) governor $(isi $G/devfreq/governor) min $MIN0 maks $(isi $G/devfreq/max_freq)"
    echo "GPU dibatasi suhu: thermal_pwrlevel $(isi $G/thermal_pwrlevel), max_pwrlevel $(isi $G/max_pwrlevel), suhu $(isi $G/temp)"
    echo "clock GPU tersedia: $(isi $G/devfreq/available_frequencies)"
    for p in 0 4 7; do echo "CPU$p: maks $(isi /sys/devices/system/cpu/cpufreq/policy$p/scaling_max_freq)"; done
    echo "blur: $(c wm disable-blur | tr '\n' ' ') | layer caching awal: $SIMPAN0 | layar ${W}x$L"
    echo "refresh: min $(settings get system min_refresh_rate 2>/dev/null </dev/null) maks $(settings get system peak_refresh_rate 2>/dev/null </dev/null)"
} > "$O" 2>&1

getar 1
JUDUL=$(printf '%-16s %4s %6s %5s %6s %5s' "UJI" "FPS" "TEPAT" "MHz" "SIBUK" "MS")
simpan 0; fase "A bawaan"
{ echo; echo "-- lapisan yang diburamkan"; c dumpsys SurfaceFlinger --comp-displays | grep -iE 'blur' | sort | uniq -c | head -n 20
  echo "-- cara tiap lapisan dirakit"; c dumpsys SurfaceFlinger --hwclayers | cut -c1-150 | head -n 60; } >> "$O"

if simpan 1; then
    fase "B blur disimpan"
    { echo "-- simpanan"; c dumpsys SurfaceFlinger --planner | grep -E 'Unflattened|Flattened|Cached sets created|Cost:' ; } >> "$O"
    simpan 0
else
    echo "B blur disimpan  tidak didukung ROM ini" | tee -a "$T/fps-mix.tabel"
fi
if [ -n "$NAIK" ] && [ -w $G/devfreq/min_freq ]; then
    echo "$NAIK" > $G/devfreq/min_freq
    fase "C GPU min $((NAIK / 1000000))"
    simpan 1 && fase "D B + C"
fi
pulihkan
trap - INT TERM HUP
getar 2

{ echo; echo "$JUDUL"; cat "$T/fps-mix.tabel"; } >> "$O"
command -v clear >/dev/null && clear 2>/dev/null
echo "HASIL (kirim screenshot ini)"
echo
echo "$JUDUL"
cat "$T/fps-mix.tabel"
echo
echo "TEPAT = frame yang selesai tepat waktu"
echo "MHz dan SIBUK = clock dan beban GPU"
echo "MS = lama GPU merakit satu layar"
echo "Setelan sudah dikembalikan. Lengkapnya:"
echo "$O"
rm -f "$S" "$H" "$H.2" "$T/fps-mix.tabel"
