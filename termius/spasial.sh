#!/system/bin/sh
# Telusuri suara kresek Audio spasial (Spatializer Dolby, libswspatializer) di ROM ingres.
# Terminal MT Manager, setelah su:
#   sh /sdcard/Download/spasial3.sh        (3 ronde: asli, deep buffer, 10 ms)
#   sh /sdcard/Download/spasial3.sh 2      (hanya ronde 2; bisa juga 1 atau 3)
# ROM yang sudah membawa Audio spasial (RROS dengan SPATIAL=1) cukup diukur apa adanya.
# Ukuran kresek paling jujur: "suara putus" = lompatan posisi HAL (disc) selama uji.
# Pakai keluaran yang SAMA di semua ronde: speaker HP, headset kabel/USB, atau Bluetooth.
#
# Yang dilakukan: menyalakan Spatializer SEMENTARA tanpa menyentuh file vendor. Salinan
# audio_policy_configuration.xml + audio_effects.xml yang sudah ditambah "spatial output" dipasang
# lewat bind mount (hilang sendiri saat reboot), lalu layanan audio dimulai ulang. Di akhir
# (juga bila dihentikan dengan Ctrl+C) semuanya dikembalikan. Kalau suara sempat hilang, reboot.
#
# Ronde (jalur thread spasial ke HAL audio sm8450, hardware/qcom-caf/sm8450/audio):
#   1 asli  flag SPATIALIZER saja. HAL sm8450 tidak mengenal flag ini, jadi memakai jalur
#           low latency: periode 240 frame = 5 ms (x2). Efek spasial Dolby harus selesai
#           tiap 5 ms; telat sedikit = kresek. Ini yang dipakai file audio teman.
#   2 deep  flag SPATIALIZER + DEEP_BUFFER: HAL memakai jalur deep buffer, 1920 frame = 40 ms.
#   3 10ms  flag SPATIALIZER + vendor.audio_hal.period_size=480: low latency 10 ms (sementara,
#           ikut mengubah jalur low latency lain sampai skrip selesai).
# Tiap ronde dicatat: ukuran periode HAL, waktu proses thread spasial (rata-rata/maks), write
# terlambat, beban CPU thread, prioritas (SCHED_FIFO?), perangkat keluaran, dan logcat terkait.
# Hasil: /sdcard/Download/spasial_log.txt

O=/sdcard/Download/spasial_log.txt
W=/data/local/tmp/spasial
LIB=/vendor/lib64/soundfx/libswspatializer.so
UUID=ccd4cf09-a79d-46c2-9aae-06a1698d6c8f
PILIH=${1:-semua}

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check media.audio_flinger 2>/dev/null | grep -q ": found"; then
    echo "Layanan audio tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

c() { "$@" </dev/null 2>&1 | cat; }
say() { echo "$*"; echo "$*" >> "$O"; }
log() { echo "$*" >> "$O"; }

SKU=$(getprop ro.boot.product.vendor.sku)
[ -n "$SKU" ] || SKU=taro
AD=/vendor/etc/audio/sku_$SKU
[ -f "$AD/audio_policy_configuration.xml" ] || AD=/vendor/etc
if [ "$(getprop persist.bluetooth.a2dp_offload.disabled)" = true ] &&
    [ -f "$AD/audio_policy_configuration_a2dp_offload_disabled.xml" ]; then
    POL=$AD/audio_policy_configuration_a2dp_offload_disabled.xml
else
    POL=$AD/audio_policy_configuration.xml
fi
FX=$AD/audio_effects.xml
[ -f "$FX" ] || FX=/vendor/etc/audio_effects.xml
PS_ASLI=$(getprop vendor.audio_hal.period_size)

mkdir -p "$W"
: > "$O"

# Pemasang bind mount: dijalankan di mount namespace init (nsenter) supaya terlihat oleh
# audioserver dan HAL audio. Lewat skrip pembantu karena nsenter toybox ikut membaca opsi
# bergaris milik perintah di belakangnya.
cat > "$W/ikat.sh" <<'EOF'
#!/system/bin/sh
terpasang() { grep -q " $1 " /proc/self/mountinfo; }
case "$1" in
pasang)
    mount -o bind "$2" "$3" && mount -o bind "$4" "$5" ;;
lepas)
    for f in "$3" "$5"; do
        n=0
        while terpasang "$f" && [ $n -lt 5 ]; do umount "$f"; n=$((n + 1)); done
    done ;;
cek)
    grep -q 'spatial output' "$3" ;;
esac
EOF
ikat() {
    if command -v nsenter >/dev/null 2>&1; then
        nsenter -t 1 -m sh "$W/ikat.sh" "$@"
    else
        sh "$W/ikat.sh" "$@"
    fi
}

# Cukup audioserver yang dihentikan: init ikut memulai ulang HAL audio (onrestart), jadi
# audio_effects.xml ikut dibaca ulang. Satu kali saja; dua kali berturut-turut membuat
# AudioService kadang bertanya sebelum Spatializer siap ("No Spatializer found").
tunggu_audio() {
    i=0
    while [ $i -lt 30 ]; do
        sleep 1
        i=$((i + 1))
        pidof audioserver >/dev/null &&
            service check media.audio_policy 2>/dev/null | grep -q ": found" && break
    done
}
mulai_ulang_audio() {
    for p in $(pidof audioserver); do kill "$p" 2>/dev/null; done
    tunggu_audio
    sleep 5
}
# Mulai ulang lalu tunggu AudioService memasang Spatializer (dibaca dari logcat $1). Bila
# AudioService tidak menemukannya, ulangi (maks 3 kali).
mulai_ulang_spasial() {
    coba=0
    while [ $coba -lt 3 ]; do
        coba=$((coba + 1))
        awal=$(wc -l < "$1")
        for p in $(pidof audioserver); do kill "$p" 2>/dev/null; done
        tunggu_audio
        hasil=""
        i=0
        while [ $i -lt 15 ]; do
            sleep 1
            i=$((i + 1))
            hasil=$(tail -n +$((awal + 1)) "$1" | grep -oE 'No Spatializer found|setting capable level to [A-Z_]+' | tail -n1)
            [ -n "$hasil" ] && break
        done
        log "   mulai ulang audio $coba: ${hasil:-tidak ada kabar dari SpatializerHelper}"
        case "$hasil" in
            "setting capable level"*) sleep 2; return 0 ;;
        esac
    done
    return 1
}
spasial_audio() {
    c dumpsys audio | awk '/^# Spatial audio/ { f = 1 } f && n < 45 { print; n++ }'
}

PULIH_SUDAH=0
pulih() {
    [ "$PULIH_SUDAH" = 1 ] && return
    PULIH_SUDAH=1
    [ -n "$LCPID" ] && kill "$LCPID" 2>/dev/null
    if [ "$MODE" = rom ]; then
        echo "Hasil lengkap: $O"
        return
    fi
    echo
    echo "Mengembalikan konfigurasi audio asli..."
    ikat lepas x "$POL" x "$FX"
    if [ "$(getprop vendor.audio_hal.period_size)" != "$PS_ASLI" ]; then
        setprop vendor.audio_hal.period_size "$PS_ASLI" 2>/dev/null
    fi
    mulai_ulang_audio
    if ikat cek x "$POL"; then
        say "PERINGATAN: konfigurasi uji masih terpasang. Reboot HP untuk mengembalikan."
    else
        say "Konfigurasi audio asli sudah kembali (tanpa spatializer)."
    fi
    echo "Hasil lengkap: $O"
}

# Salinan uji: tambah pustaka + efek spatializer, mixPort "spatial output" di modul primary,
# dan rute ke speaker, headset kabel, USB, Bluetooth (A2DP).
buat_uji() {
    if grep -q 'libswspatializer' "$FX"; then
        cp -f "$FX" "$W/fx.xml"
    else
        awk -v u="$UUID" '
            /<\/libraries>/ && !l { print "        <library name=\"spatializer\" path=\"libswspatializer.so\"/>"; l = 1 }
            /<\/effects>/ && !e { print "        <effect name=\"spatializer\" library=\"spatializer\" uuid=\"" u "\"/>"; e = 1 }
            { print }
            END { if (!l || !e) exit 3 }' "$FX" > "$W/fx.xml" || return 1
    fi
    awk -v F="$1" '
        /<module[^>]*name="primary"/ { prim = 1 }
        prim && /<\/mixPorts>/ && !m {
            print "                <mixPort name=\"spatial output\" role=\"source\" flags=\"" F "\">"
            print "                    <profile name=\"\" format=\"AUDIO_FORMAT_PCM_16_BIT\""
            print "                             samplingRates=\"48000\" channelMasks=\"AUDIO_CHANNEL_OUT_STEREO\"/>"
            print "                </mixPort>"
            m = 1
        }
        prim && /<route / { r = ($0 ~ /sink="(Speaker|Wired Headset|Wired Headphones|USB Device Out|USB Headset Out|BT A2DP Out|BT A2DP Headphones|BT A2DP Speaker)"/) }
        prim && r && /sources="/ { sub(/sources="/, "sources=\"spatial output,"); r = 0; n++ }
        /<\/module>/ { prim = 0 }
        { print }
        END { if (!m || !n) exit 3 }' "$POL" > "$W/pol.xml" || return 1
    chcon u:object_r:vendor_configs_file:s0 "$W/fx.xml" "$W/pol.xml" 2>/dev/null
    chmod 644 "$W/fx.xml" "$W/pol.xml"
}

# Blok thread spasial dari dumpsys media.audio_flinger.
blok_spasial() {
    c dumpsys media.audio_flinger | awk '
        /^(Output|Input) thread / { f = ($0 ~ /\(SPATIALIZER\)/) }
        f { print }'
}
ambil() { sed -n "s/^ *$1: *\([0-9][0-9]*\).*/\1/p" | head -n1; }
maks() { grep -m1 "$1" | sed -n 's/.*max=\([0-9.]*\).*/\1/p'; }
rata() { grep -m1 "$1" | sed -n 's/.*ave=\([0-9.]*\).*/\1/p'; }
ticks() { awk '{print $14 + $15}' "/proc/$1/task/$2/stat" 2>/dev/null; }
# "disc" di Timestamp stats = posisi HAL melompat (suara putus/kresek), dihitung sejak thread dibuat.
putus() { sed -n 's/.*Timestamp stats: n=[0-9]* disc=\([0-9]*\).*/\1/p' | head -n1; }
kebijakan() {
    awk '{ p = $41; s = (p == 1 ? "SCHED_FIFO" : (p == 2 ? "SCHED_RR" : "biasa (CFS)"));
           if (p == 1 || p == 2) s = s " prio " $40; print s }' "/proc/$1/task/$2/stat" 2>/dev/null
}

RINGKAS=""
LCPID=""

ronde() {
    NO=$1; NAMA=$2; FLAGS=$3; PS=$4
    say ""
    say "=================== Ronde $NO: $NAMA ==================="
    if [ "$NO" = ROM ]; then
        LC=$W/logcatROM.txt
        logcat -v time -b main,system,crash -T "$(date '+%m-%d %H:%M:%S.000')" > "$LC" 2>/dev/null &
        LCPID=$!
        ronde_ukur
        return
    fi
    log "flags: $FLAGS   vendor.audio_hal.period_size: ${PS:-bawaan}"
    ikat lepas x "$POL" x "$FX"
    if ! buat_uji "$FLAGS"; then
        say "GAGAL membuat salinan uji (format file audio vendor tidak dikenali). Ronde dilewati."
        return
    fi
    if [ -n "$PS" ]; then
        setprop vendor.audio_hal.period_size "$PS" 2>/dev/null
        if [ "$(getprop vendor.audio_hal.period_size)" != "$PS" ]; then
            say "GAGAL mengubah vendor.audio_hal.period_size (izin properti). Ronde dilewati."
            return
        fi
    elif [ "$(getprop vendor.audio_hal.period_size)" != "$PS_ASLI" ]; then
        setprop vendor.audio_hal.period_size "$PS_ASLI" 2>/dev/null
    fi
    ikat pasang "$W/pol.xml" "$POL" "$W/fx.xml" "$FX"
    if ! ikat cek x "$POL"; then
        say "GAGAL memasang konfigurasi uji (bind mount). Ronde dilewati."
        return
    fi
    # logcat direkam terus selama ronde (buffer HP cepat penuh, logcat -d bisa kehilangan awal ronde).
    LC=$W/logcat$NO.txt
    logcat -v time -b main,system,crash -T "$(date '+%m-%d %H:%M:%S.000')" > "$LC" 2>/dev/null &
    LCPID=$!
    sleep 1
    echo "Memulai ulang layanan audio (musik akan berhenti sebentar)..."
    if ! mulai_ulang_spasial "$LC"; then
        say "Spatializer tidak terpasang setelah 3 kali mulai ulang audio. Ronde dilewati."
        kill "$LCPID" 2>/dev/null
        grep -iE 'spatial|AudioPolicy.*(error|fail)|libswspat|Dlb' "$LC" | tail -60 >> "$O"
        RINGKAS="$RINGKAS
$NO $NAMA: Spatializer tidak terpasang"
        return
    fi

    ronde_ukur
}

# Bagian pengukuran ronde (dipakai juga untuk ROM yang sudah membawa Audio spasial).
ronde_ukur() {
    log "-- Spatializer di audio policy:"
    c dumpsys media.audio_policy | grep -i -m8 'spatial' >> "$O"

    echo
    echo "1. Putar musik (YouTube Music, Spotify, dll) lewat keluaran yang sama dengan ronde lain."
    echo "2. Nyalakan Audio spasial: Setelan > Suara & getaran > Audio spasial"
    echo "   (untuk speaker: sakelar Speaker ponsel; Bluetooth: di detail perangkat Bluetooth)."
    echo "3. Kembali ke sini lalu tekan Enter."
    B1=""
    n=0
    while [ $n -lt 3 ]; do
        read -r _
        B1=$(blok_spasial)
        [ -n "$B1" ] && break
        n=$((n + 1))
        echo "Thread spasial belum ada: Audio spasial belum aktif, musik belum jalan, atau keluaran"
        echo "bukan headset/Bluetooth. Periksa lalu tekan Enter lagi."
    done
    log "-- AudioService (dumpsys audio, Spatial audio):"
    spasial_audio >> "$O"
    if [ -z "$B1" ]; then
        say "Thread spasial tidak pernah muncul. Ronde dilewati."
        kill "$LCPID" 2>/dev/null
        log "-- logcat:"
        grep -iE 'spatial|AudioPolicy.*(error|fail)|libswspat|Dlb' "$LC" | tail -60 >> "$O"
        RINGKAS="$RINGKAS
$NO $NAMA: thread spasial tidak muncul"
        return
    fi
    PID=$(pidof audioserver | awk '{print $1}')
    TID=$(echo "$B1" | sed -n '1s/.*, tid \([0-9]*\),.*/\1/p')
    K1=$(ticks "$PID" "$TID")
    S1=$(date +%s)
    W1=$(echo "$B1" | ambil 'Total writes')
    D1=$(echo "$B1" | ambil 'Delayed writes')
    P1=$(echo "$B1" | putus)
    echo
    echo "Sekarang keluar ke Shopee/Chrome/YouTube dan scroll terus minimal 30 detik, musik tetap"
    echo "jalan. Dengarkan kresek. Setelah itu kembali ke sini dan tekan Enter."
    read -r _
    S2=$(date +%s)
    B2=$(blok_spasial)
    K2=$(ticks "$PID" "$TID")
    printf "Tadi terdengar kresek? (y = ya, t = tidak): "
    read -r JAWAB
    case "$JAWAB" in y|Y|ya|Ya) JAWAB=ya ;; t|T|tidak|Tidak|n|N) JAWAB=tidak ;; *) JAWAB="?" ;; esac

    DUR=$((S2 - S1))
    [ "$DUR" -gt 0 ] || DUR=1
    HZ=$(echo "$B2" | ambil 'Sample rate')
    [ -n "$HZ" ] || HZ=48000
    HALF=$(echo "$B2" | ambil 'HAL frame count')
    NORM=$(echo "$B2" | ambil 'Normal frame count')
    W2=$(echo "$B2" | ambil 'Total writes')
    D2=$(echo "$B2" | ambil 'Delayed writes')
    P2=$(echo "$B2" | putus)
    PUTUS=$(( ${P2:-0} - ${P1:-0} ))
    PMAX=$(echo "$B2" | maks 'Process time ms')
    PAVE=$(echo "$B2" | rata 'Process time ms')
    JMAX=$(echo "$B2" | maks 'jitter ms')
    DEV=$(echo "$B2" | sed -n 's/^ *Output devices: *//p' | head -n1)
    PER=$(awk -v f="${NORM:-0}" -v h="$HZ" 'BEGIN { if (f > 0) printf "%.1f", f * 1000 / h; else print "?" }')
    CPU="?"
    [ -n "$K1" ] && [ -n "$K2" ] && CPU=$(awk -v a="$K1" -v b="$K2" -v d="$DUR" 'BEGIN { printf "%.0f", (b - a) / d }')
    KEB=$(kebijakan "$PID" "$TID")

    say "Perangkat keluaran : $DEV"
    say "Periode HAL        : ${HALF:-?} frame (thread ${NORM:-?} frame = ${PER} ms)"
    say "Waktu proses efek  : rata-rata ${PAVE:-?} ms, maks ${PMAX:-?} ms (batas = periode)"
    say "Jitter tulis HAL   : maks ${JMAX:-?} ms"
    say "Write selama uji   : $(( ${W2:-0} - ${W1:-0} )) kali, terlambat $(( ${D2:-0} - ${D1:-0} )) kali (${DUR} detik)"
    say "Beban CPU thread   : ${CPU}% satu inti   prioritas: ${KEB:-?}"
    say "Suara putus (HAL)  : $PUTUS kali selama uji (ukuran kresek; 0 = bersih)"
    say "Kresek (kata kamu) : $JAWAB"
    LEWAT=$(awk -v p="${PMAX:-0}" -v q="$PER" 'BEGIN { if (q + 0 > 0 && p + 0 >= q + 0) print "YA"; else print "tidak" }')
    say "Proses > periode   : $LEWAT"
    RINGKAS="$RINGKAS
$NO $NAMA: periode ${PER} ms, putus $PUTUS kali, CPU ${CPU}%, kresek $JAWAB"

    log ""
    log "-- Blok thread spasial (sesudah uji):"
    echo "$B2" >> "$O"
    log "-- Thread FIFO di HAL audio:"
    for p in $(pgrep -f 'android.hardware.audio.service' 2>/dev/null); do
        for t in /proc/$p/task/*; do
            pol=$(awk '{print $41}' "$t/stat" 2>/dev/null)
            [ "$pol" = 1 ] || [ "$pol" = 2 ] || continue
            uc=$(sed -n 's/^uclamp\.min *: *\([0-9]*\).*/\1/p' "$t/sched" 2>/dev/null | head -n1)
            log "  $(cat "$t/comm" 2>/dev/null) tid ${t##*/}: $(awk '{print "policy " $41 " prio " $40 " cpu " $39}' "$t/stat") uclamp.min ${uc:-?}"
        done
    done
    kill "$LCPID" 2>/dev/null
    log "-- logcat ronde $NO:"
    grep -iE 'spatial|HAL output buffer size|priority boost|util_min|underrun|xrun|glitch|libswspat|AHAL.*(err|fail)|PAL.*(err|fail)|Dlb' "$LC" | tail -100 >> "$O"
}

say "== spasial.sh v4 (ukur suara putus) $(date '+%d/%m/%Y %H:%M:%S')"
say "ROM: $(getprop ro.build.display.id)"
say "Kernel: $(uname -r)"
log "sku: $SKU   policy: $POL   efek: $FX"
log "ro.audio.spatializer_enabled=$(getprop ro.audio.spatializer_enabled)"
log "ro.audio.stereo_spatialization_enabled=$(getprop ro.audio.stereo_spatialization_enabled)"
log "persist.vendor.audio.spatializer.speaker_enabled=$(getprop persist.vendor.audio.spatializer.speaker_enabled)"
log "audio.spatializer.priority=$(getprop audio.spatializer.priority) audio.spatializer.effect.util_clamp_min=$(getprop audio.spatializer.effect.util_clamp_min)"
# Blob Dolby: libdlbpreg 64-bit 29592 byte = blob API 33 hardware_dolby sony-A17-test
DP=$(wc -c < /vendor/lib64/libdlbpreg.so 2>/dev/null)
case "$DP" in 29592) DV="API 33 (sony-A17-test)";; "") DV="tidak ada";; *) DV="lama ($DP byte)";; esac
say "Dolby libdlbpreg: $DV   uclamp efek spasial: $(getprop audio.spatializer.effect.util_clamp_min)"
log "audio.spatializer.priority=$(getprop audio.spatializer.priority)"
log "persist.bluetooth.a2dp_offload.disabled=$(getprop persist.bluetooth.a2dp_offload.disabled)"
log "vendor.audio_hal.period_size=$PS_ASLI"
log "-- Codec Bluetooth:"
c dumpsys bluetooth_manager | grep -iE 'current codec|codec type|mCodecConfig' | head -n5 >> "$O"

if [ ! -f "$LIB" ]; then
    say "ROM ini tidak membawa $LIB, jadi Spatializer Dolby tidak bisa diuji."
    exit 1
fi
if [ "$(getprop ro.audio.spatializer_enabled)" != true ]; then
    say "ro.audio.spatializer_enabled bukan true: Android tidak akan menampilkan Audio spasial."
    exit 1
fi
MODE=uji
if ikat cek x "$POL"; then
    # Sisa uji sebelumnya (bind mount) dilepas dulu; kalau masih ada, berarti ROM sendiri sudah
    # membawa Audio spasial: cukup diukur apa adanya (tanpa mengubah apa pun).
    ikat lepas x "$POL" x "$FX"
    if ikat cek x "$POL"; then
        MODE=rom
        say "ROM ini sudah membawa Audio spasial: diukur apa adanya, tidak ada yang diubah."
    fi
fi

trap 'pulih; exit 1' INT TERM HUP

[ "$MODE" = rom ] && PILIH=ROM
case "$PILIH" in
    ROM) ronde ROM "Audio spasial bawaan ROM" "" "" ;;
    1) ronde 1 "asli (5 ms)" "AUDIO_OUTPUT_FLAG_SPATIALIZER" "" ;;
    2) ronde 2 "deep buffer (40 ms)" "AUDIO_OUTPUT_FLAG_SPATIALIZER AUDIO_OUTPUT_FLAG_DEEP_BUFFER" "" ;;
    3) ronde 3 "low latency 10 ms" "AUDIO_OUTPUT_FLAG_SPATIALIZER" 480 ;;
    *)
        ronde 1 "asli (5 ms)" "AUDIO_OUTPUT_FLAG_SPATIALIZER" ""
        ronde 2 "deep buffer (40 ms)" "AUDIO_OUTPUT_FLAG_SPATIALIZER AUDIO_OUTPUT_FLAG_DEEP_BUFFER" ""
        ronde 3 "low latency 10 ms" "AUDIO_OUTPUT_FLAG_SPATIALIZER" 480
        ;;
esac

pulih
say ""
say "=================== RINGKASAN ==================="
say "$RINGKAS"
say ""
say "Kirim tangkapan layar ringkasan ini, atau file $O."
