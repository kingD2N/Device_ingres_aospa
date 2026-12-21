#!/system/bin/sh
# suaralag: cek suara hilang + aplikasi musik/video lag (Infinity X dan ROM lain, 21/12/2026).
# Hanya membaca. Putar lagu dulu sampai suara hilang/lag, lalu jalankan di MT Manager setelah su.
# Hasil: /sdcard/Download/suaralag.txt

OUT=/sdcard/Download/suaralag.txt

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan su dulu."
    exit 1
fi

{
    echo "suaralag $(date)"
    echo "rom: $(getprop ro.build.display.id) | $(getprop ro.build.version.release) | $(getprop ro.build.version.incremental)"
    echo "build: $(getprop ro.build.fingerprint)"
    echo "kernel: $(uname -r) | $(cat /proc/version 2>/dev/null)"
    echo "uptime: $(cat /proc/uptime)"

    echo
    echo "--- properti audio/Dolby"
    getprop | grep -i -E 'dolby|spatial|dax|ingres\.dolby|audio\.offload|util_clamp' | head -n 80

    echo
    echo "--- proses audio (waktu mulai: makin baru = baru restart)"
    for p in audioserver android.hardware.audio.service vendor.audio-hal vendor.dolby; do
        for pid in $(pidof $p 2>/dev/null); do
            echo "$p pid=$pid mulai=$(ps -o STIME= -p $pid 2>/dev/null) $(cat /proc/$pid/cmdline 2>/dev/null | tr '\0' ' ')"
        done
    done
    ps -A -o PID,STIME,NAME | grep -i -E 'audio|dolby|dms|dax' | head -n 30

    echo
    echo "--- library efek Dolby"
    for f in /vendor/lib64/soundfx/libswdap.so /vendor/lib64/soundfx/libdlbvol.so \
             /vendor/lib64/soundfx/libswspatializer.so /vendor/lib64/libdlbpreg.so \
             /vendor/lib64/soundfx/libdlbpreg.so; do
        [ -f "$f" ] && echo "$(sha1sum "$f" | cut -c1-12) $(stat -c %s "$f") $f"
    done

    echo
    echo "--- logcat crash"
    logcat -d -b crash | tail -n 400

    echo
    echo "--- tombstone audio terbaru"
    ls -lt /data/tombstones 2>/dev/null | head -n 15
    n=0
    for t in $(ls -t /data/tombstones/tombstone_* 2>/dev/null | grep -v '\.pb$'); do
        grep -q -E 'audio|dolby|libswdap|libdlb|soundfx' "$t" 2>/dev/null || continue
        echo "===== $t"
        head -n 45 "$t"
        n=$((n + 1))
        [ $n -ge 3 ] && break
    done

    echo
    echo "--- jumlah crash audio di logcat"
    logcat -d -b all 2>/dev/null | grep -c -E 'SIGILL|SIGSEGV|SIGABRT'
    logcat -d -b all 2>/dev/null | grep -E 'Fatal signal|SIGILL|libswdap|DAP_CPDP|died|binderDied' \
        | grep -i -E 'audio|dolby|dap|dlb|effect' | tail -n 60

    echo
    echo "--- dumpsys audio_flinger (efek)"
    dumpsys media.audio_flinger | cat | grep -E 'Effect ID|name:|implementor|Session State|Global session refs|Output thread|Standby|Total writes|Underruns' | head -n 150

    echo
    echo "--- logcat audio (akhir)"
    logcat -d -b main,system | grep -i -E \
        'AudioFlinger|audio_hw|AHAL|PAL:|DMS|dolby|DlbDap|libswdap|spatializ|EffectHalAidl|EffectsFactory|audioserver|died' \
        | tail -n 1200
} > "$OUT" 2>&1

echo "Selesai. Kirim file: $OUT"
