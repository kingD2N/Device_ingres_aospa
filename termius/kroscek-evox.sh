#!/system/bin/sh
# Kroscek fitur ROM EvoX ingres (kernel 5.10 maupun 6.6) langsung di HP. Hanya membaca,
# tidak mengubah apa pun. Dijalankan sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/kroscek-evox.sh
# Hasil: /sdcard/Download/kroscek-evox.txt

O=/sdcard/Download/kroscek-evox.txt

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check window 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (window) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

c() { "$@" </dev/null 2>&1 | cat; }
ok() { echo "[OK]    $*"; }
no() { echo "[TIDAK] $*"; }
info() { echo "[info]  $*"; }
node() {   # $1 = keterangan, $2 = path; ada dan bisa ditulis?
    if [ -e "$2" ]; then
        if [ -w "$2" ]; then ok "$1 ($2)"; else ok "$1 ($2, baca saja)"; fi
    else
        no "$1 ($2 tidak ada)"
    fi
}
pkg() {    # $1 = keterangan, $2 = nama paket, $3 = harus ada (1) / harus tidak ada (0)
    if pm path "$2" </dev/null >/dev/null 2>&1; then
        [ "$3" = 1 ] && ok "$1 terpasang ($2)" || no "$1 masih terpasang ($2)"
    else
        [ "$3" = 1 ] && no "$1 tidak terpasang ($2)" || ok "$1 tidak ada ($2)"
    fi
}
prop() {   # $1 = keterangan, $2 = properti, $3 = nilai yang diharapkan
    v=$(getprop "$2")
    [ "$v" = "$3" ] && ok "$1 ($2=$v)" || no "$1 ($2=${v:-kosong}, harusnya $3)"
}

K=$(uname -r)
case "$K" in 6.6*) K66=1 ;; *) K66=0 ;; esac

{
echo "== ROM: $(getprop ro.lineage.display.version)$(getprop ro.evolution.display.version)"
echo "   build $(getprop ro.build.date) / $(getprop ro.build.type) / $(getprop ro.build.tags)"
echo "   kernel $K"
echo

echo "== Dasar ROM"
prop "Tanda tangan release-keys" ro.build.tags release-keys
state=$(getprop ro.crypto.state)
[ "$state" = unencrypted ] && ok "Decrypt (/data tanpa enkripsi)" || no "Decrypt (ro.crypto.state=${state:-kosong})"
info "Maintainer: $(getprop ro.evolution.maintainer)$(getprop ro.lineage.maintainer)"
info "Refresh rate: peak=$(c settings get system peak_refresh_rate) min=$(c settings get system min_refresh_rate)"
z=$(cat /sys/block/zram0/disksize 2>/dev/null)
[ -n "$z" ] && info "zram: $(awk -v z="$z" 'BEGIN { printf "%d", z / 1048576 }') MB, $(cat /sys/block/zram0/comp_algorithm 2>/dev/null | tr -d '\n')"
info "I/O scheduler sda: $(cat /sys/block/sda/queue/scheduler 2>/dev/null)"
info "TCP: $(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null) (tersedia: $(cat /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null))"
echo

echo "== Aplikasi bawaan"
pkg "Ingres Parts" org.ingres.parts 1
pkg "CPU/GPU per Aplikasi (IngresPerf)" org.ingres.perf 1
pkg "Launcher3" com.android.launcher3 1
pkg "Game Space EvoX (harus dibuang)" io.chaldeaprjkt.gamespace 0
pkg "Glimpse" org.lineageos.glimpse 1
pkg "Aperture" org.lineageos.aperture 1
pkg "MIUI Camera" com.android.camera 1
if [ "$K66" = 1 ]; then
    # sejak 10/12/2026 kamera bawaan 6.6 kembali MIUI Camera; GCam hanya kalau dibuild GCAM=1
    pkg "GCam AGC (hanya kalau dibuild GCAM=1)" com.agc.gcam92 0
fi
info "Paket Dolby: $(c pm list packages | grep -i dolby | sed 's/package://' | tr '\n' ' ')"
info "Paket LED/GameKeys: $(c pm list packages | grep -i -E 'led|gamekey' | sed 's/package://' | tr '\n' ' ')"
echo

echo "== Node kernel yang dipakai Ingres Parts"
node "Batas cas / input_suspend" /sys/class/qcom-battery/input_suspend
node "Cas malam / night_charging" /sys/class/qcom-battery/night_charging
node "Arus cas (FCC)" /sys/class/power_supply/battery/constant_charge_current
node "Profil thermal" /sys/devices/virtual/thermal/thermal_message/sconfig
node "Sentuhan 480 Hz" /sys/devices/virtual/touch/touch_dev/bump_sample_rate
node "Mode warna Flat" /sys/devices/virtual/mi_display/disp_feature/disp-DSI-0/disp_param
node "Overlay FPS" /sys/class/drm/sde-crtc-0/measured_fps
node "GPU min" /sys/class/kgsl/kgsl-3d0/devfreq/min_freq
node "GPU maks" /sys/class/kgsl/kgsl-3d0/devfreq/max_freq
for p in 0 4 7; do node "CPU policy$p" /sys/devices/system/cpu/cpufreq/policy$p/scaling_max_freq; done
g=$(getprop init.svc.gamekeyd)
[ "$g" = running ] && ok "GameKeys (gamekeyd berjalan)" || no "GameKeys (gamekeyd: ${g:-tidak ada})"
echo

echo "== Layar dan GPU"
hdr=$(c dumpsys display | grep -o -i -E "supportedHdrTypes=\[[^]]*\]|mSupportedHdrTypes=\[[^]]*\]|HdrCapabilities[^}]*\}" | head -1)
info "HDR dilaporkan: ${hdr:-tidak terbaca}"
c dumpsys SurfaceFlinger | grep -q -i "DOLBY_VISION" && ok "Dolby Vision tercantum di SurfaceFlinger" || no "Dolby Vision tidak tercantum di SurfaceFlinger"
prop "Dukungan Dolby Vision (vendor)" ro.vendor.display.dolbyvision.support true
if [ "$K66" = 1 ]; then
    q=$(sha1sum /vendor/lib64/libdisplayqos.so 2>/dev/null | cut -d' ' -f1)
    case "$q" in
        cc1ad235f3f900c4a07d51f8f1e360ad668cec5e) ok "libdisplayqos tambalan DPU waipio (komposisi hardware)" ;;
        f343cea67a30e7417e26d6e7048ca5bcf1c0e839) no "libdisplayqos belum ditambal (semua lapisan dirakit GPU)" ;;
        *) info "libdisplayqos sha1 ${q:-tidak ada}" ;;
    esac
    b=/sys/class/kgsl/kgsl-3d0/devfreq/boost_up_threshold
    [ -e $b ] && ok "Pengatur GPU cepat naik (boost_up_threshold=$(cat $b), boost_down_threshold=$(cat ${b%up_threshold}down_threshold))" \
              || no "Pengatur GPU cepat naik belum ada (ROM build lama)"
fi
info "GPU: $(cat /sys/class/kgsl/kgsl-3d0/devfreq/governor 2>/dev/null) $(cat /sys/class/kgsl/kgsl-3d0/devfreq/min_freq 2>/dev/null)-$(cat /sys/class/kgsl/kgsl-3d0/devfreq/max_freq 2>/dev/null) Hz"
echo

echo "== Audio"
info "Dolby: dax.support=$(getprop ro.vendor.audio.dolby.dax.support) dap_bypassed_on_tiny_volume=$(getprop ro.vendor.dolby.dap_bypassed_on_tiny_volume)"
info "Spatial audio: spatializer_enabled=$(getprop ro.audio.spatializer_enabled)"
a2=$(ls /vendor/etc/audio_policy_configuration_a2dp_offload_disabled.xml /vendor/etc/audio/sku_*/audio_policy_configuration_a2dp_offload_disabled.xml 2>/dev/null | head -1)
[ -n "$a2" ] && ok "Konfigurasi A2DP saat offload dimatikan ($a2)" || no "Konfigurasi A2DP saat offload dimatikan tidak ada"
echo

echo "== Fitur kernel MIX (hanya bila kernel GitHub mix dipasang)"
grep -q adios /sys/block/sda/queue/scheduler 2>/dev/null && ok "ADIOS" || info "ADIOS tidak ada"
grep -q htcp /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null && ok "TCP HTCP" || info "TCP HTCP tidak ada"
[ -e /dev/ntsync ] && ok "ntsync" || info "ntsync tidak ada"
[ -d /sys/class/misc/boeffla_wakelock_blocker ] && ok "Boeffla wakelock blocker" || info "Boeffla wakelock blocker tidak ada"
} > "$O" 2>&1

cat "$O"
echo
echo "selesai: $O"
