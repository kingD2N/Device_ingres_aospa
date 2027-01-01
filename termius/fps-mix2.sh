#!/system/bin/sh
# Uji kedua kelancaran scroll MIX OS, tanpa build. Lanjutan fps-mix.sh.
#
# Uji pertama: GPU hanya terpakai 25%, tapi satu layar dirakit 6,4 ms. Perakitnya (benang RenderEngine
# di SurfaceFlinger) oleh Android dikurung di inti kecil (CPU 0-3), dan kaca pulau dinamis menambah
# satu putaran blur lagi di sana. Yang dibandingkan:
#   A = bawaan
#   B = perakit layar di inti besar (CPU 4-7)
#   C = B, dan benang utama SurfaceFlinger juga
#   D = C, dengan calon nilai harian: governor walt bawaan Qualcomm, batas 1,79 / 1,88 / 2,17 GHz
#   E = D tanpa pulau dinamis
# Semuanya dikembalikan di akhir (juga bila dihentikan), dan hilang setelah reboot.
# Nyalakan musik dulu supaya pulaunya tampil, lalu di MT Manager setelah su:
#   sh /sdcard/Download/fps-mix2.sh
# Hasil: tabel di layar dan /sdcard/Download/fps-mix2.txt

O=${FPS_OUT:-/sdcard/Download/fps-mix2.txt}
T=${FPS_TMP:-/data/local/tmp}
P=${FPS_PROC:-/proc}
K=${FPS_CPUSET:-/dev/cpuset}
RUN=$T/fps-mix2.run
S=$T/fps-mix2.smp
H=$T/fps-mix2.hasil
TAB=$T/fps-mix2.tabel
TUNGGU=${FPS_TUNGGU:-12}
DETIK=${FPS_DETIK:-8}
PULAU=status_bar_show_dynamic_island
CF=${FPS_CPUFREQ:-/sys/devices/system/cpu/cpufreq}

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
SF=$(pidof surfaceflinger 2>/dev/null | cut -d' ' -f1)
RE=
for t in "$P/$SF"/task/*; do
    case "$(head -n 1 "$t/comm" 2>/dev/null)" in RenderEngine*) RE="$RE ${t##*/}" ;; esac
done
RE=${RE# }; RE1=${RE%% *}
if [ -z "$SF" ] || [ -z "$RE" ] || ! service check SurfaceFlinger 2>/dev/null | grep -q ": found"; then
    echo "Perakit layar tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

c() { "$@" </dev/null 2>&1 | cat; }
tempat() { t=$(head -n 1 "$P/$SF/task/$1/cpuset" 2>/dev/null); echo "${t:-/system-background}"; }
ASAL_RE=$(tempat "$RE1"); ASAL_SF=$(tempat "$SF")
pindah() {   # $1 = kelompok inti, sisanya benang
    d=$1; shift
    for t in "$@"; do echo "$t" > "$K$d/tasks" 2>/dev/null || return 1; done
}
getar() {
    n=$1
    while [ "$n" -gt 0 ]; do
        cmd vibrator_manager synced -f oneshot 200 </dev/null >/dev/null 2>&1
        sleep 0.5
        n=$((n - 1))
    done
}
pulau() { settings put system $PULAU "$1" </dev/null >/dev/null 2>&1; }
PULAU0=$(c settings get system $PULAU)
case "$PULAU0" in 0|1) ;; *) PULAU0=1 ;; esac

UK=$(c wm size | grep -oE '[0-9]+x[0-9]+' | tail -n 1)
W=${UK%x*}; L=${UK#*x}
case "$W$L" in ''|*[!0-9]*) W=1080; L=2400 ;; esac
X=$((W * 60 / 100)); Y1=$((L * 42 / 100)); Y2=$((L * 74 / 100))

contoh() {   # inti yang sedang dipakai perakit layar
    : > "$S"
    while [ -f "$RUN" ]; do
        cut -d' ' -f39 "$P/$SF/task/$RE1/stat" >> "$S" 2>/dev/null
        sleep 0.1
    done
}
geser() {
    akhir=$(($(date +%s) + $1)); k=0
    while [ "$(date +%s)" -lt "$akhir" ]; do
        if [ $((k % 6)) -lt 3 ]; then a=$Y1; b=$Y2; else a=$Y2; b=$Y1; fi
        input swipe $X $a $X $b 120 </dev/null >/dev/null 2>&1
        sleep 0.5
        k=$((k + 1))
    done
}
lama() { cut -d' ' -f1 "$P/$SF/task/$1/schedstat" 2>/dev/null; }   # waktu CPU yang dipakai, ns
hitung() {   # $1 nama, $2 berkas, $3 $4 waktu perakit, $5 $6 waktu benang utama
    awk -v nama="$1" -v smp="$S" -v r0="$3" -v r1="$4" -v m0="$5" -v m1="$6" '
        BEGIN { per = 1000 / 120 }
        /^presentToPresent histogram is as below/ && !sudah { ambil = 1; sudah = 1; next }
        ambil { ambil = 0
            for (i = 1; i <= NF; i++) { split($i, p, /ms=/); ms = p[1] + 0; n = p[2] + 0
                if (!n || ms > 60) continue
                v = int(ms / per + 0.5); if (v < 1) v = 1
                total += n; jalan += n * v; if (v == 1) pas += n } }
        /^averageRenderEngineTiming = / && !rs { re = $3; rs = 1 }
        /^totalFrames = / && !ts { tf = $3; ts = 1 }
        END {
            while ((getline b < smp) > 0) { if (b ~ /^[0-9]+$/) { n2++; if (b + 0 > 3) besar++ } }
            if (!total || !tf) { printf "%-15s gerakan tidak terbaca\n", nama; exit }
            printf "%-15s %4d %5d%% %5.1f %5.1f %5.1f %4d%%\n", nama, total / (jalan * per) * 1000 + 0.5,
                pas * 100 / total, re, (r1 - r0) / 1000000 / tf, (m1 - m0) / 1000000 / tf, n2 ? besar * 100 / n2 : 0
        }' "$2"
}
fase() {
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    geser 2
    touch "$RUN"; contoh & anak=$!
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    r0=$(lama "$RE1"); m0=$(lama "$SF")
    geser "$DETIK"
    r1=$(lama "$RE1"); m1=$(lama "$SF")
    c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 > "$H"
    rm -f "$RUN"; wait $anak 2>/dev/null
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    hitung "$1" "$H" "$r0" "$r1" "$m0" "$m1" | tee -a "$TAB"
    { echo; echo "== $1"; echo "perakit di $(tempat "$RE1"), utama di $(tempat "$SF")"
      echo "inti yang dipakai (inti:sampel): $(sort "$S" | uniq -c | awk '{ printf "%s:%s ", $2, $1 }')"
      for p in 0 4 7; do echo "CPU$p: $(c cat "$CF/policy$p/scaling_governor") $(c cat "$CF/policy$p/scaling_cur_freq") / $(c cat "$CF/policy$p/scaling_max_freq")"; done
      sed -n '/^totalFrames/,/^renderEngineTiming histogram/p' "$H" | grep -vE '^refreshRate|^compositionStrategy' | head -n 20
    } >> "$O"
}
# Nilai harian sementara. scaling_max_freq yang terbaca sudah dipotong suhu, jadi nilai asalnya diambil
# dari yang dipasang CPU/GPU per Aplikasi (properti), atau batas pabriknya bila itu dimatikan.
harian() {
    for x in 0:1785600:1267200 4:1881600:1555200 7:2169600:1728000; do
        k=${x%%:*}; x=${x#*:}; d=$CF/policy$k
        echo walt > "$d/scaling_governor" 2>/dev/null
        echo "${x%:*}" > "$d/scaling_max_freq" 2>/dev/null
        echo "${x#*:}" > "$d/walt/hispeed_freq" 2>/dev/null
        echo 1 > "$d/walt/pl" 2>/dev/null
    done
}
for k in 0 4 7; do eval "GOV$k=$(c cat "$CF/policy$k/scaling_governor" | tr -cd 'a-z_')"; done
asal() {
    for k in 0 4 7; do
        d=$CF/policy$k; eval "g=\$GOV$k"
        [ -z "$g" ] || echo "$g" > "$d/scaling_governor" 2>/dev/null
        m=$(getprop "sys.ingres.perf.cpu${k}_max"); [ -n "$m" ] || m=$(c cat "$d/cpuinfo_max_freq")
        case "$m" in ''|*[!0-9]*) ;; *) echo "$m" > "$d/scaling_max_freq" 2>/dev/null ;; esac
    done
}
pulihkan() {
    rm -f "$RUN"
    [ -z "$NILAI" ] || asal
    pindah "$ASAL_RE" $RE
    pindah "$ASAL_SF" "$SF"
    [ -z "$DIUBAH" ] || pulau "$PULAU0"
    rmdir "$K/fps-mix" 2>/dev/null
}
trap 'pulihkan; echo; echo "Dihentikan, semua setelan dikembalikan."; exit 1' INT TERM HUP

mkdir "$K/fps-mix" 2>/dev/null
echo 0 > "$K/fps-mix/mems" 2>/dev/null
if ! echo 4-7 > "$K/fps-mix/cpus" 2>/dev/null || ! pindah /fps-mix "$RE1"; then
    pulihkan
    echo "Kernel ini menolak pemindahan inti. Kirim screenshot ini."
    exit 1
fi
pindah "$ASAL_RE" "$RE1"

echo "UJI SCROLL KE-2 (sekitar 1 menit)"
echo "0. Musik sudah menyala dan pulau dinamisnya tampil."
echo "1. Dalam $TUNGGU detik, buka aplikasi yang sama seperti uji pertama."
echo "2. Saat HP bergetar 1x, letakkan. Jangan disentuh."
echo "3. Saat bergetar 2x, kembali ke sini."
sleep "$TUNGGU"

rm -f "$TAB"
{
    echo "build: $(getprop ro.build.display.id) | MIX OS $(getprop ro.mixos.version) | kernel $(uname -r)"
    echo "perakit: $RE di $ASAL_RE ($(c cat "$K$ASAL_RE/cpus")) | utama: $SF di $ASAL_SF"
    echo "mesin: $(getprop debug.renderengine.backend) | top-app $(c cat "$K/top-app/cpus") | foreground $(c cat "$K/foreground/cpus")"
    echo "pulau dinamis: $PULAU0 | layar ${W}x$L"
} > "$O" 2>&1

getar 1
JUDUL=$(printf '%-15s %4s %6s %5s %5s %5s %5s' "UJI" "FPS" "TEPAT" "MS" "CPU" "SF" "BESAR")
fase "A bawaan"
pindah /fps-mix $RE;   fase "B inti besar"
pindah /fps-mix "$SF"; fase "C B + utama"
NILAI=1; harian;       fase "D nilai harian"
DIUBAH=1; pulau 0; sleep 1
fase "E tanpa pulau"
pulihkan
trap - INT TERM HUP
getar 2

{ echo; echo "$JUDUL"; cat "$TAB"; } >> "$O"
command -v clear >/dev/null && clear 2>/dev/null
echo "HASIL (kirim screenshot ini)"
echo
echo "$JUDUL"
cat "$TAB"
echo
echo "TEPAT = frame yang selesai tepat waktu"
echo "MS = lama merakit satu layar"
echo "CPU, SF = kerja CPU per frame (ms)"
echo "BESAR = bagian waktu di inti besar"
echo "Setelan sudah dikembalikan. Lengkapnya:"
echo "$O"
rm -f "$S" "$H" "$TAB"
