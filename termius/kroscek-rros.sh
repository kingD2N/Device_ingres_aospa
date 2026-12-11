#!/system/bin/sh
# Kroscek total ROM RROS (ResurrectedRemix 17) ingres langsung di HP. Hanya membaca,
# tidak mengubah apa pun. Dijalankan sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/kroscek-rros.sh
# Ulangi dulu bugnya (geser ke atas -> gelembung sampai getar nyangkut / layar buram),
# lalu langsung jalankan skrip ini supaya log-nya masih ada.
# Ringkasan: /sdcard/Download/kroscek-rros.txt
# Log lengkap: /sdcard/Download/kroscek-rros/ (logcat, dmesg, getar, gelembung, crash)

O=/sdcard/Download/kroscek-rros.txt
D=/sdcard/Download/kroscek-rros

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
warn() { echo "[CEK]   $*"; }
info() { echo "[info]  $*"; }
node() {   # $1 = keterangan, $2 = path
    if [ -e "$2" ]; then ok "$1 ($2)"; else no "$1 ($2 tidak ada)"; fi
}
pkg() {    # $1 = keterangan, $2 = paket, $3 = harus ada (1) / harus tidak ada (0)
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

rm -rf "$D"
mkdir -p "$D"

# --- simpan log lengkap dulu (sebelum buffer bergeser)
c logcat -d -b all -v threadtime > "$D/logcat.txt"
c logcat -d -b crash -v threadtime > "$D/crash.txt"
c dmesg > "$D/dmesg.txt"
c dumpsys vibrator_manager > "$D/vibrator_manager.txt"
c dumpsys activity service SystemUIService WMShell bubbles > "$D/bubbles.txt"
c dumpsys activity service TouchInteractionService > "$D/recents.txt"
c getprop > "$D/getprop.txt"
c dumpsys dropbox > "$D/dropbox.txt"
ls -lt /data/tombstones /data/anr > "$D/tombstone_anr.txt" 2>&1
cat /proc/bus/input/devices > "$D/input_devices.txt" 2>&1

{
echo "== ROM"
info "Versi: $(getprop ro.rr.display.version)$(getprop ro.modversion) / LineageOS $(getprop ro.lineage.display.version)"
info "Build: $(getprop ro.build.date) / $(getprop ro.build.type) / $(getprop ro.build.tags)"
info "Kernel: $(uname -r)"
prop "Tanda tangan release-keys" ro.build.tags release-keys
st=$(getprop ro.crypto.state)
[ "$st" = unencrypted ] && ok "Decrypt (/data tanpa enkripsi)" || no "Decrypt (ro.crypto.state=${st:-kosong})"
info "SELinux: $(getenforce 2>/dev/null)"
echo

echo "== Layanan yang mati / restart terus"
bad=$(grep -E '^\[init\.svc\.[^]]*\]: \[restarting\]' "$D/getprop.txt")
[ -n "$bad" ] && { warn "Layanan restart terus:"; echo "$bad"; } || ok "Tidak ada layanan yang restart terus"
for s in vendor.qti.vibrator gamekeyd surfaceflinger audioserver; do
    v=$(getprop init.svc.$s)
    [ -n "$v" ] && info "$s: $v"
done
echo

echo "== Getar (vibrator)"
hal=$(grep -iE '^\[init\.svc\.[^]]*vib[^]]*\]' "$D/getprop.txt")
[ -n "$hal" ] && info "HAL: $(echo $hal)" || no "Layanan HAL getar tidak terdaftar di init"
ff=$(awk 'BEGIN{RS=""} /[Hh]aptic|[Vv]ibra|aw86/' "$D/input_devices.txt" | grep -E '^N: |^B: FF' | tr '\n' ' ')
[ -n "$ff" ] && info "Input getar (driver): $ff" || info "Tidak ada input force-feedback getar (pakai jalur LED vibrator)"
[ -e /sys/class/leds/vibrator ] && info "LED vibrator: activate=$(cat /sys/class/leds/vibrator/activate 2>/dev/null) state=$(cat /sys/class/leds/vibrator/state 2>/dev/null)"
grep -m3 -iE 'capabilities|supportedEffects|supportedPrimitives' "$D/vibrator_manager.txt" | sed 's/^ */        /'
cur=$(grep -m2 -iE 'currentVibration|mCurrentVibration|isVibrating' "$D/vibrator_manager.txt" | tr -s ' ' | tr '\n' ' ')
info "Getar saat ini: ${cur:-tidak terbaca}"
nl=$(grep -c 'launcher3' "$D/vibrator_manager.txt")
nt=$(grep -i 'launcher3' "$D/vibrator_manager.txt" | grep -ci 'tick')
[ "$nt" -gt 20 ] && warn "Riwayat getar: $nl dari Launcher3, $nt TICK (getar berulang gestur geser ke atas)" \
                 || info "Riwayat getar: $nl dari Launcher3, $nt TICK"
hp=$(grep -c -iE 'vibrator.*(fail|error|timeout)|IVibrator.*(fail|died)' "$D/logcat.txt")
[ "$hp" -gt 0 ] && { warn "Error HAL getar di logcat: $hp baris"; grep -iE 'vibrator.*(fail|error|timeout)|IVibrator.*(fail|died)' "$D/logcat.txt" | tail -8; } \
                || ok "Tidak ada error HAL getar di logcat"
echo

echo "== Gestur geser ke atas (Launcher3)"
rc=$(grep -m1 -oE 'ComponentInfo\{[^}]*TouchInteractionService\}|[a-z0-9_.]+/[A-Za-z0-9_.$]*TouchInteractionService' "$D/recents.txt")
info "Penyedia recents: ${rc:-tidak terbaca}"
info "Peran Home: $(c cmd role get-role-holders android.app.role.HOME)"
pf=$(cat /data/data/com.android.launcher3/shared_prefs/*.xml /data/user_de/0/com.android.launcher3/shared_prefs/*.xml 2>/dev/null \
     | grep -oE '<[^>]*"pref_(start_freeform_by_gesture|overview_gesture_action|start_freeform_progress)"[^>]*>[^<]*(</string>)?' | tr '\n' ' ')
info "Setelan gestur: ${pf:-belum pernah diubah (bawaan: mati / freeform / 20)}"
info "Launcher3: $(c dumpsys package com.android.launcher3 | grep -m1 -E 'lastUpdateTime' | tr -s ' ')"
echo

echo "== Gelembung (bubbles)"
info "notification_bubbles=$(c settings get global notification_bubbles)"
grep -m12 -iE 'bubbles?:|selected|expanded|isExpanded|stack|overflow|taskId|appBubble' "$D/bubbles.txt" | sed 's/^ */        /'
be=$(grep -iE 'Bubble|LaunchOrConvert|TaskView' "$D/logcat.txt" | grep -E ' [EW] |Exception|FATAL' )
if [ -n "$be" ]; then
    warn "Error/peringatan gelembung di logcat: $(echo "$be" | wc -l) baris (10 terakhir):"
    echo "$be" | tail -10
else
    ok "Tidak ada error gelembung di logcat"
fi
ta=$(grep -c 'Unexpected task appeared' "$D/logcat.txt")
[ "$ta" -gt 0 ] && warn "Gestur dibatalkan karena task muncul saat animasi recents: $ta kali"
echo

echo "== Crash aplikasi & sistem"
for p in com.android.systemui com.android.launcher3 com.android.settings system_server org.ingres.parts org.ingres.perf; do
    n=$(grep -c -E "(Process: $p|>>> $p <<<|Cmd line: $p)" "$D/crash.txt")
    [ "$n" -gt 0 ] && warn "$p crash $n kali" || ok "$p tidak crash"
done
oc=$(grep -E '^Process: |>>> ' "$D/crash.txt" | sed -E 's/.*Process: ([^,]*).*/\1/; s/.*>>> ([^ ]*) <<<.*/\1/' | sort | uniq -c | sort -rn | head -8)
[ -n "$oc" ] && { info "Semua proses yang crash (jumlah):"; echo "$oc"; }
info "Tombstone/ANR terbaru:"; grep -E 'tombstone_|anr_' "$D/tombstone_anr.txt" | head -6
echo

echo "== SELinux ditolak (avc denied), 15 teratas"
dn=$(cat "$D/dmesg.txt" "$D/logcat.txt" | grep 'avc:  denied' \
     | sed -E 's/.*denied  \{ ([^}]*)\}.*scontext=u:r:([^:]*):.*tcontext=u:[a-z_]*:([^:]*):.*tclass=([a-z_]*).*/\2 -> \3 (\4: \1)/' \
     | sort | uniq -c | sort -rn | head -15)
[ -n "$dn" ] && echo "$dn" || ok "Tidak ada avc denied"
echo

echo "== Aplikasi & fitur ingres"
pkg "Ingres Parts" org.ingres.parts 1
pkg "CPU/GPU per Aplikasi (IngresPerf)" org.ingres.perf 1
pkg "Launcher3" com.android.launcher3 1
pkg "MIUI Camera" com.android.camera 1
pkg "Glimpse" org.lineageos.glimpse 1
info "Paket Dolby: $(c pm list packages | grep -i dolby | sed 's/package://' | tr '\n' ' ')"
g=$(getprop init.svc.gamekeyd)
[ "$g" = running ] && ok "GameKeys (gamekeyd berjalan)" || no "GameKeys (gamekeyd: ${g:-tidak ada})"
node "LED aw22xxx" /sys/class/leds/aw22xxx_led
node "Arus cas (FCC)" /sys/class/power_supply/battery/constant_charge_current
node "Sentuhan 480 Hz" /sys/devices/virtual/touch/touch_dev/bump_sample_rate
info "Refresh rate: peak=$(c settings get system peak_refresh_rate) min=$(c settings get system min_refresh_rate)"
} > "$O" 2>&1

cp "$O" "$D/ringkasan.txt"
cd /sdcard/Download && tar -czf kroscek-rros.tar.gz kroscek-rros 2>/dev/null

cat "$O"
echo
echo "selesai: $O"
echo "log lengkap: /sdcard/Download/kroscek-rros.tar.gz"
