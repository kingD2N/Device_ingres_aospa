#!/system/bin/sh
# Kroscek Ingres Parts langsung di HP. Hanya membaca, tidak mengubah apa pun.
# Jalankan sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/cekparts.sh
# Supaya hasilnya lengkap: buka Ingres Parts dulu dan nyalakan fitur yang mau dicek
# (batas cas, bypass, cas dingin, mode game, overlay FPS, sentuhan 480 Hz), lalu jalankan skrip ini.
# Ringkasan tampil di layar. Laporan lengkap: /sdcard/Download/cekparts.txt

O=/sdcard/Download/cekparts.txt
P=org.ingres.parts

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check package 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (package) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

c() { "$@" </dev/null 2>&1 | cat; }
ok() { echo "[OK]    $*"; }
no() { echo "[TIDAK] $*"; }
warn() { echo "[CEK]   $*"; }
info() { echo "[info]  $*"; }
sec() { echo ""; echo "== $* =="; }
rd() { cat "$1" 2>/dev/null | head -c 120 | tr '\n' ' ' | sed 's/ *$//'; }
lbl() { ls -Zd "$1" 2>/dev/null | awk '{print $1}'; }
gp() { getprop "$1"; }

main() {
    echo "Kroscek Ingres Parts - $(date '+%d-%m-%Y %H:%M:%S')"
    echo "ROM    : $(gp ro.build.display.id) | Android $(gp ro.build.version.release)"
    echo "Kernel : $(uname -r)"
    echo "SELinux: $(getenforce)"

    sec "1. Aplikasi"
    APK=$(c pm path $P | sed -n 's/^package://p' | head -1)
    if [ -n "$APK" ]; then ok "terpasang: $APK"; else no "Ingres Parts tidak terpasang di ROM ini"; return; fi
    case "$APK" in /system_ext/priv-app/*) ok "lokasi priv-app system_ext";; *) warn "lokasi tidak biasa (seharusnya /system_ext/priv-app)";; esac
    DP=$(c dumpsys package $P)
    info "versi: $(echo "$DP" | grep -m1 'versionName=' | sed 's/.*versionName=//')"
    info "update terakhir: $(echo "$DP" | grep -m1 'lastUpdateTime=' | sed 's/.*lastUpdateTime=//')"
    if echo "$DP" | grep -m1 'privateFlags=' | grep -q PRIVILEGED; then ok "aplikasi privileged"; else no "bukan privileged (izin sistem bisa ditolak)"; fi
    SIGP=$(echo "$DP" | grep -m1 'signatures=' | grep -o 'signatures:\[[^]]*\]')
    SIGA=$(c dumpsys package android | grep -m1 'signatures=' | grep -o 'signatures:\[[^]]*\]')
    if [ -n "$SIGP" ] && [ "$SIGP" = "$SIGA" ]; then ok "ditandatangani kunci platform ROM ($SIGP)"
    else no "tanda tangan beda dengan kunci platform ROM (app $SIGP, ROM $SIGA)"; fi
    EN=$(echo "$DP" | grep -m1 -o ' enabled=[0-9]' | tr -dc 0-9)
    case "$EN" in 2|3|4) no "aplikasi dinonaktifkan (enabled=$EN)";; *) ok "aplikasi aktif";; esac

    sec "2. Proses"
    PID=$(pidof $P)
    if [ -n "$PID" ]; then
        ok "berjalan (pid $PID)"
        CTX=$(cat /proc/$PID/attr/current 2>/dev/null | tr -d '\0')
        info "domain SELinux: $CTX"
        case "$CTX" in *platform_app*) ok "domain platform_app";; *) warn "domain bukan platform_app";; esac
        ST=$(awk '{print $22}' /proc/$PID/stat 2>/dev/null)
        HZ=100; UP=$(awk '{print int($1)}' /proc/uptime)
        [ -n "$ST" ] && info "umur proses: $(( UP - ST / HZ )) detik (uptime HP $UP detik)"
    else
        no "proses tidak berjalan (app persistent, seharusnya selalu jalan)"
    fi
    if c dumpsys activity processes $P | grep -q 'persistent'; then ok "proses persistent"; else info "status persistent tidak terbaca"; fi

    sec "3. Crash / ANR"
    CR=$(c logcat -d -b crash | grep -c "Process: $P")
    DB=$(c dumpsys dropbox --print system_app_crash | grep -c "Process: $P")
    AN=$(c dumpsys dropbox --print system_app_anr | grep -c "Process: $P")
    if [ "$CR$DB$AN" = "000" ]; then ok "tidak ada crash/ANR tercatat"
    else no "crash (logcat) $CR, crash (dropbox) $DB, ANR $AN"
        c logcat -d -b crash | grep -A25 "Process: $P" | head -60 | sed 's/^/    /'
        c dumpsys dropbox --print system_app_crash | grep -A25 "Process: $P" | head -40 | sed 's/^/    /'
    fi

    sec "4. Izin"
    for p in RECEIVE_BOOT_COMPLETED MANAGE_ACTIVITY_TASKS QUERY_ALL_PACKAGES SYSTEM_ALERT_WINDOW \
        DEVICE_POWER MODIFY_AUDIO_SETTINGS CHANGE_COMPONENT_ENABLED_STATE WRITE_SECURE_SETTINGS \
        FORCE_STOP_PACKAGES WRITE_SETTINGS CONTROL_DISPLAY_BRIGHTNESS CONTROL_DISPLAY_COLOR_TRANSFORMS \
        REAL_GET_TASKS KILL_BACKGROUND_PROCESSES START_ACTIVITIES_FROM_BACKGROUND VIBRATE READ_LOGS \
        POST_NOTIFICATIONS GRANT_RUNTIME_PERMISSIONS BATTERY_STATS; do
        g=$(echo "$DP" | grep -m1 " android.permission.$p: granted=" | sed 's/.*granted=\([a-z]*\).*/\1/')
        case "$g" in true) ok "$p";; false) no "$p ditolak";; *) no "$p tidak ada di daftar izin";; esac
    done
    info "appops overlay: $(c appops get $P SYSTEM_ALERT_WINDOW | head -1)"

    sec "5. Menu di Setelan"
    if c cmd package query-activities --brief -a com.android.settings.action.EXTRA_SETTINGS | grep -q "$P/"; then
        ok "entri Ingres Parts ada di halaman utama Setelan"
    else no "entri Setelan tidak terdaftar"; fi
    for x in org.lineageos.leds:LED org.ingres.perf:CPU/GPU-per-Aplikasi org.lunaris.dolby:Dolby org.ingres.gamekeys:GameKeys; do
        pk=${x%%:*}; nm=${x#*:}
        if [ -n "$(c pm path $pk)" ]; then ok "$nm ($pk) terpasang"; else info "$nm ($pk) tidak ada di ROM ini (tombolnya disembunyikan)"; fi
    done

    sec "6. rc init dan properti"
    RC=/system_ext/etc/init/init.ingres_parts.rc
    if [ -f "$RC" ]; then ok "$RC ($(grep -c 'on property:sys.ingres.parts' $RC) pemicu)"; else no "$RC tidak ada (batas cas, bypass, thermal, sentuh tidak jalan)"; fi
    PC=$(getprop -Z sys.ingres.parts.fcc 2>/dev/null)
    case "$PC" in *ingres_parts_prop*) ok "label properti: $PC";; "") warn "label properti tidak terbaca";; *) no "label properti salah: $PC";; esac
    getprop | grep 'sys.ingres.parts' | sed 's/^/    /'
    [ -z "$(getprop | grep 'sys.ingres.parts')" ] && info "belum ada properti diisi (fitur masih bawaan semua)"
    info "persist.log.tag: [$(gp persist.log.tag)] (harus kosong supaya log jalan)"

    sec "7. Node sistem (baca + label)"
    QB=/sys/class/qcom-battery
    PSY=""
    for d in "/sys/devices/platform/soc/soc:qcom,pmic_glink/soc:qcom,pmic_glink:qcom,battery_charger/power_supply/battery" \
             "/sys/devices/platform/soc/soc:xm_battmngr/power_supply/battery"; do
        [ -d "$d" ] && { PSY=$d; break; }
    done
    [ -n "$PSY" ] && ok "power_supply/battery: $PSY" || no "folder power_supply/battery tidak ketemu (info baterai kosong)"
    for n in "$QB/input_suspend" "$QB/night_charging" "$QB/real_type" "$QB/power_max" "$QB/fg1_soh" \
             "$PSY/charge_full" "$PSY/charge_full_design" "$PSY/cycle_count" "$PSY/current_now" \
             "$PSY/constant_charge_current" \
             /sys/devices/virtual/thermal/thermal_message/sconfig \
             /sys/devices/virtual/touch/touch_dev/bump_sample_rate \
             /sys/devices/virtual/mi_display/disp_feature/disp-DSI-0/disp_param \
             /sys/class/drm/sde-crtc-0/measured_fps; do
        v=$(rd "$n"); case "$n" in *bump_sample_rate|*disp_param) [ -z "$v" ] && v="<hanya tulis>";; esac
        if [ -e "$n" ]; then ok "$n = $v [$(lbl "$(readlink -f "$n")")]"; else no "$n tidak ada"; fi
    done

    sec "8. Nilai properti sudah ditulis ke node?"
    same() { # $1 nama, $2 properti, $3 node
        pv=$(gp "$2"); nv=$(rd "$3")
        if [ -z "$pv" ]; then info "$1: belum pernah diatur app (node $nv)"
        elif [ "$pv" = "$nv" ]; then ok "$1: properti $pv = node $nv"
        else no "$1: properti $pv, node $nv (init tidak menulis / ditimpa yang lain)"; fi
    }
    same "putus input (batas cas/bypass)" sys.ingres.parts.input_suspend "$QB/input_suspend"
    same "cas malam (Optimal 80%)" sys.ingres.parts.night_charging "$QB/night_charging"
    same "profil thermal" sys.ingres.parts.sconfig /sys/devices/virtual/thermal/thermal_message/sconfig
    # bump_sample_rate hanya bisa ditulis: driver sentuh (goodix/fts) tidak punya fungsi baca untuk
    # laju lapor, jadi isinya selalu kosong. Buktinya dari log kernel driver (ingres: FTS,
    # "fts_set_report_rate report rate:1 successfully") + tidak ada avc.
    TB=$(gp sys.ingres.parts.touch_boost)
    TL=$(dmesg 2>/dev/null | grep -iE 'report rate switch|report_rate|report rate' | tail -1)
    TD=$( { dmesg 2>/dev/null; c logcat -d -b all; } | grep 'avc: *denied' | grep -c 'vendor_sysfs_touch')
    if [ -z "$TB" ]; then info "sentuhan 480 Hz: belum pernah diatur app"
    elif [ "$TD" != 0 ]; then no "sentuhan 480 Hz: init ditolak SELinux menulis bump_sample_rate ($TD kali)"
    else
        case "$TB:$TL" in
            1:*480*|0:*240*|1:*"rate:1 "*|0:*"rate:0 "*) ok "sentuhan 480 Hz: properti $TB, driver: ${TL#*] }";;
            *:) ok "sentuhan 480 Hz: properti $TB, tulis tidak ditolak (node memang tidak bisa dibaca, log driver tidak ada)";;
            *) warn "sentuhan 480 Hz: properti $TB, log driver terakhir: ${TL#*] }";;
        esac
    fi
    F=$(gp sys.ingres.parts.fcc)
    case "$F" in
        "") info "arus cas (FCC): belum pernah diatur app";;
        -1) info "arus cas (FCC): dilepas ke ADSP (-1), node sekarang $(rd "$PSY/constant_charge_current")";;
        *) same "arus cas (FCC)" sys.ingres.parts.fcc "$PSY/constant_charge_current";;
    esac
    info "status cas: $(rd /sys/class/power_supply/battery/status), $(rd /sys/class/power_supply/battery/capacity)%, arus $(rd "$PSY/current_now")"

    sec "9. Tombol bahu (GameKeys)"
    info "layanan gamekeyd: $(gp init.svc.gamekeyd) | sys.ingres.parts.gamekeys=[$(gp sys.ingres.parts.gamekeys)]"
    A11=$(settings get secure enabled_accessibility_services 2>/dev/null)
    info "aksesibilitas aktif: $A11"
    case "$A11" in *org.ingres.parts*) ok "layanan aksesibilitas Ingres Parts aktif";; *) info "layanan aksesibilitas Ingres Parts mati (hanya dinyalakan bila tombol bahu/toolbox dipakai)";; esac

    sec "10. Suhu (thermal HAL)"
    c dumpsys thermalservice | grep -iE 'cpu_therm|battery|skin' | head -8 | sed 's/^/    /'

    sec "11. Setelan tersimpan Ingres Parts"
    PX=/data/user_de/0/$P/shared_prefs/parts.xml
    if [ -f "$PX" ]; then ok "$PX"; sed 's/^/    /' "$PX" | head -80
    else info "belum ada setelan tersimpan (semua bawaan)"; fi
    BH=/data/user_de/0/$P/files/battery_history.csv
    [ -f "$BH" ] && info "riwayat baterai: $(wc -l < "$BH") baris, terakhir: $(tail -1 "$BH")" || info "riwayat baterai belum ada"

    sec "12. SELinux ditolak (avc)"
    AV=$( { dmesg 2>/dev/null; c logcat -d -b all; } | grep 'avc: *denied' | \
        grep -E 'platform_app|ingres_parts|vendor_sysfs_battery_supply|vendor_sysfs_graphics|vendor_sysfs_touch|vendor_sysfs_displayfeature|sysfs_thermal|org\.ingres\.parts' | \
        sed 's/.*avc: *denied/denied/' | sort | uniq -c | sort -rn | head -25)
    if [ -z "$AV" ]; then ok "tidak ada penolakan SELinux untuk Ingres Parts"; else warn "ada penolakan SELinux:"; echo "$AV" | sed 's/^/    /'; fi

    sec "13. Log Ingres Parts"
    LG=$(c logcat -d -v time -s IngresParts:V IngresPartsOverlay:V IngresPartsSpeaker:V IngresPartsWatcher:V)
    NE=$(echo "$LG" | grep -c ' E/')
    NW=$(echo "$LG" | grep -c ' W/')
    if [ "$NE" = 0 ]; then ok "tidak ada error di log ($NW peringatan)"; else no "$NE error, $NW peringatan di log"; fi
    echo "$LG" | grep -v '^-----' | tail -60 | sed 's/^/    /'
    echo "  -- baris lain yang menyebut $P:"
    c logcat -d -v time | grep "$P" | grep -iE 'exception|fatal|denied|anr|error|fail' | tail -20 | sed 's/^/    /'

    sec "14. CPU/GPU per Aplikasi (IngresPerf)"
    if [ -n "$(c pm path org.ingres.perf)" ]; then
        [ -n "$(pidof org.ingres.perf)" ] && ok "org.ingres.perf berjalan" || info "org.ingres.perf tidak sedang jalan"
        [ -f /system_ext/etc/init/init.ingres_perf.rc ] && ok "init.ingres_perf.rc ada" || no "init.ingres_perf.rc tidak ada"
        getprop | grep 'sys.ingres.perf' | head -10 | sed 's/^/    /'
    else info "IngresPerf tidak ada di ROM ini"; fi

    sec "15. Notifikasi (peringatan suhu, boros layar mati, laporan game, pengisian)"
    NP=$(echo "$DP" | grep -m1 " android.permission.POST_NOTIFICATIONS: granted=")
    case "$NP" in
        *granted=true*) ok "izin notifikasi diberikan" ;;
        *granted=false*) no "izin notifikasi ditolak: semua notifikasi Ingres Parts tidak muncul" ;;
        *) no "izin notifikasi tidak ada di daftar izin" ;;
    esac
    [ -n "$NP" ] && info "flag izin: $(echo "$NP" | sed -n 's/.*flags=//p')"
    info "appops: $(c appops get $P POST_NOTIFICATION | head -1)"
    ND=$(c dumpsys notification --noredact)
    AS=$(echo "$ND" | grep -m1 "AppSettings: $P (")
    if [ -z "$AS" ]; then
        no "Ingres Parts belum terdaftar di layanan notifikasi (channel belum dibuat)"
    else
        info "$(echo "$AS" | sed 's/^ *//')"
        case "$AS" in *importance=NONE*) no "notifikasi aplikasi dimatikan (Setelan > Aplikasi > Ingres Parts > Notifikasi)" ;; esac
    fi
    for ch in battery_alerts:peringatan-baterai game_reports:laporan-game; do
        id=${ch%%:*}; nm=${ch#*:}
        L=$(echo "$ND" | grep -m1 "NotificationChannel{mId='$id'")
        imp=$(echo "$L" | sed -n 's/.*mImportance=\([0-9-]*\).*/\1/p')
        case "$imp" in
            "") no "channel $nm ($id) belum dibuat" ;;
            0) no "channel $nm ($id) dimatikan pengguna" ;;
            *) ok "channel $nm ($id) aktif, importance $imp" ;;
        esac
    done
    # Notifikasi pengisian (Ingres Parts 20/12/2026 ke atas): channel dibuat saat app mulai.
    L=$(echo "$ND" | grep -m1 "NotificationChannel{mId='charging_status'")
    imp=$(echo "$L" | sed -n 's/.*mImportance=\([0-9-]*\).*/\1/p')
    case "$imp" in
        "") info "channel status-pengisian belum ada (Ingres Parts lama tanpa notifikasi pengisian)" ;;
        0) no "channel status-pengisian (charging_status) dimatikan pengguna: notifikasi saat dicas tidak muncul" ;;
        *) ok "channel status-pengisian (charging_status) aktif, importance $imp" ;;
    esac
    CN=$(grep -o 'name="charge_notif" value="[a-z]*"' /data/user_de/0/$P/shared_prefs/parts.xml 2>/dev/null | sed 's/.*value="//;s/"//')
    info "sakelar notifikasi pengisian: ${CN:-true (bawaan)}"
    PL=$(c dumpsys battery | grep -m1 -E 'AC powered: true|USB powered: true|Wireless powered: true')
    if [ -n "$PL" ] && [ -n "$imp" ] && [ "$imp" != 0 ] && [ "${CN:-true}" = true ]; then
        if echo "$ND" | grep -qE "key=[0-9]+\|$P\|100[45]\|"; then ok "sedang dicas: notifikasi pengisian / cas selesai tampil"
        else no "sedang dicas tapi notifikasi pengisian tidak tampil"; fi
    fi
    info "notifikasi Ingres Parts yang tampil sekarang: $(echo "$ND" | grep -c "pkg=$P ")"
    info "jangan ganggu (zen_mode, 0 = mati): $(settings get global zen_mode)"
    info "heads-up global (1 = nyala): $(settings get global heads_up_notifications_enabled)"
    NL=$(c logcat -d -v time -s IngresParts:V | grep -A3 -E 'Gagal (membuat channel|memberi izin|menampilkan) notifikasi' | tail -12)
    if [ -n "$NL" ]; then warn "log notifikasi:"; echo "$NL" | sed 's/^/    /'; else ok "tidak ada kegagalan notifikasi di log"; fi
}

main > "$O" 2>&1

echo "Laporan lengkap: $O"
echo ""
grep -E '^\[TIDAK\]|^\[CEK\]' "$O"
NOK=$(grep -c '^\[OK\]' "$O"); NNO=$(grep -c '^\[TIDAK\]' "$O"); NCK=$(grep -c '^\[CEK\]' "$O")
echo ""
echo "Hasil: $NOK OK, $NNO TIDAK, $NCK perlu dicek"
[ "$NNO$NCK" = "00" ] && echo "Ingres Parts berjalan normal."
echo "Kirim file cekparts.txt ke chat kalau ada yang TIDAK/CEK."
