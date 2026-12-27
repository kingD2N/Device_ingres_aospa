#!/system/bin/sh
# Cek kenapa kaca (aplikasi transparan) atau gelembung aplikasi tidak jalan, plus catatan crash terakhir.
# Hanya membaca: tidak mengubah setelan. Daftar aplikasi di setelan kaca TIDAK ditulis, hanya jumlahnya.
#
# Sebelumnya: buka aplikasi Claude satu layar penuh, coba buat gelembung sekali, lalu jalankan ini
# di terminal MT Manager setelah `su`. Hasil: Download/kaca-cek.txt
F=/sdcard/Download/kaca-cek.txt
D=${KACA_CEK_ROOT:-}
APP=com.anthropic.claude

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi

judul() { echo; echo "######## $1"; }

# Jumlah kemunculan teks $2 di dalam APK/JAR $1 (dex bisa terkompresi).
isi() {
    [ -f "$1" ] || { echo "$2: berkas $1 tidak ada"; return; }
    n=0
    for i in "" 2 3 4 5 6 7 8 9 10 11 12; do
        c=$(unzip -p "$1" "classes$i.dex" 2>/dev/null | grep -ac "$2")
        n=$((n + ${c:-0}))
    done
    if [ "$n" -gt 0 ]; then echo "$2: ADA"; else echo "$2: TIDAK ADA"; fi
}

{
    judul "ROM"
    for p in ro.build.version.incremental ro.system.build.date ro.build.type ro.product.device \
             ro.config.low_ram ro.surface_flinger.supports_background_blur persist.sys.sf.disable_blurs; do
        echo "$p=$(getprop $p)"
    done
    uname -r
    echo "nyala sejak: $(uptime | cat)"
    dumpsys package org.ingres.parts 2>/dev/null | cat | grep -E 'versionName|lastUpdateTime|codePath' | sort -u

    judul "TAMBALAN"
    isi "$D/system/framework/framework.jar" IngresGlassConfig
    isi "$D/system/framework/services.jar" IngresWindowFx
    isi "$D/system/framework/services.jar" ScreenOnEffect
    SU=$(pm path com.android.systemui 2>/dev/null | cat | head -n 1 | sed 's/^package://')
    isi "$D$SU" ingres_bubbles_ready
    ls -l "$D/system/framework/framework.jar" "$D/system/lib64/libhwui.so" "$D$SU" 2>&1

    judul "SETELAN"
    for ns in secure global system; do
        settings list $ns 2>/dev/null | cat \
            | grep -iE '^ingres_|bubble|freeform|resizab|window_blur|^low_power=|ui_night_mode=|always_finish|reduce_transp' \
            | grep -v '^ingres_glass_apps=' | cut -c1-160 | sed "s/^/$ns /"
    done
    G=$(settings get secure ingres_glass_apps 2>/dev/null | cat)
    P=$(echo "$G" | cut -d';' -f5)
    echo "secure ingres_glass_apps=$(echo "$G" | cut -d';' -f1-4) (mode;redup;blur;kartu)"
    echo "    aplikasi di daftar: $(echo "$P" | tr ',' '\n' | grep -c .), Claude ada di daftar: $(echo ",$P," | grep -q ",$APP," && echo ya || echo tidak)"
    cmd uimode night 2>&1 | cat

    judul "SAKELAR GELEMBUNG"
    aflags list 2>/dev/null | cat | grep -iE 'bubble_anything|create_any_bubble|enable_bubble_bar|bubble_to_fullscreen' | tr -s ' ' | head -n 12
    device_config list 2>/dev/null | cat | grep -iE 'bubble' | head -n 20
    echo "SystemUI menyala sejak: $(ps -A -o STIME,NAME 2>/dev/null | cat | grep 'com.android.systemui$')"

    judul "JENDELA CLAUDE"
    dumpsys window windows 2>/dev/null | cat \
        | awk -v a="$APP/" '/^ *Window #/ { on = index($0, a) > 0 } on' \
        | grep -E 'Window #|mAttrs|fl=|pfl=|fmt=|[Bb]lur|dim|mFrame|frame=|isOnScreen|windowingMode' | cut -c1-260 | head -n 40

    judul "CRASH TERBARU (nama saja)"
    ls -t "$D/data/system/dropbox" 2>/dev/null | grep -E 'crash|anr|wtf|tombstone' | head -n 25

    judul "ISI CRASH"
    k=0
    for f in $(ls -t "$D/data/system/dropbox" 2>/dev/null | grep -E 'crash|tombstone' | head -n 60); do
        t=$(zcat "$D/data/system/dropbox/$f" 2>/dev/null || cat "$D/data/system/dropbox/$f")
        printf '%s\n' "$t" | head -n 12 | grep -qE 'devicelock|com\.android\.systemui|org\.ingres\.parts|system_server|launcher|surfaceflinger' || continue
        k=$((k + 1)); [ $k -gt 6 ] && break
        echo "== $f"; printf '%s\n' "$t" | head -n 45 | cut -c1-240
    done
    [ $k = 0 ] && echo "tidak ada yang terkait"

    judul "LOG"
    logcat -d -v time -b main,system,crash 2>/dev/null \
        | grep -aE 'IngresGlass|IngresBubbles|IngresWindowFx|ScreenOnEffect|IngresParts|FATAL EXCEPTION|(E|W)/[^:]*(Bubble|WindowManagerShell|WMShell)|RescueParty|PackageWatchdog|(E|W)/.*aconfig' \
        | cut -c1-260 | tail -n 160

    judul "AKHIR"
} > "$F" 2>&1

echo "SELESAI. Kirim berkas ini: Download/kaca-cek.txt"
