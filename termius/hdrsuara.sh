#!/system/bin/sh
# hdrsuara: merekam kenapa video HDR tanpa suara saat JamesDSP aktif (Lunaris, 21/12/2026).
# Hanya membaca, kecuali: JamesDSP dimatikan 25 detik di fase 2 lalu dinyalakan lagi.
# Jalankan di MT Manager setelah su, lalu langsung putar video HDR-nya. Ikuti notifikasi.
# Hasil: /sdcard/Download/hdrsuara.txt

OUT=/sdcard/Download/hdrsuara.txt
JDSP_RCV=james.dsp/me.timschneeberger.rootlessjamesdsp.receiver.PowerStateReceiver

if [ "$(id -u)" != 0 ]; then
    echo "Jalankan su dulu."
    exit 1
fi

if [ "$1" != jalan ]; then
    nohup sh "$0" jalan >/dev/null 2>&1 &
    echo "Mulai. Sekarang buka dan PUTAR video HDR-nya (jangan dijeda)."
    echo "Ikuti notifikasi 'Tes suara HDR'. Selesai sekitar 70 detik."
    echo "Hasil: $OUT"
    exit 0
fi

note() {
    cmd notification post -t "Tes suara HDR" hdrsuara "$1" >/dev/null 2>&1
}

jdsp() {
    am broadcast -a me.timschneeberger.rootlessjamesdsp.SET_POWER_STATE -n "$JDSP_RCV" \
        --ez rootlessjamesdsp.enabled "$1" >/dev/null 2>&1
}

snap() {
    echo
    echo "################ $1 ($(date +%T)) ################"
    echo "--- dumpsys audio: pemutaran"
    dumpsys audio | cat | sed -n '/playback activity/,/recording activity/p' | head -n 80
    echo "--- audio_policy: output"
    dumpsys media.audio_policy | cat | sed -n '/Outputs/,/Inputs/p' | head -n 300
    echo "--- audio_flinger"
    dumpsys media.audio_flinger | cat
    echo "--- logcat"
    logcat -d -b main,system,crash | grep -i -E \
        'AudioFlinger|AudioTrack|AudioPolicy|APM_|AudioSink|DefaultAudioSink|ExoPlayer|MediaCodec|CCodec|Codec2|AudioEffect|EffectsFactory|jamesdsp|james\.dsp|RootAudioProc|offload|IEC61937|e-?ac3|ac4|passthrough|AHAL|audio_hw' \
        | tail -n 1500
}

{
    echo "hdrsuara $(date)"
    echo "build: $(getprop ro.build.fingerprint)"
    echo "--- properti audio"
    getprop | grep -i -E 'dolby|spatial|offload|passthrough|audio\.deep|audio\.direct|audio\.ac3|eac3' | head -n 60
    echo "--- setelan JamesDSP"
    cat /data/data/james.dsp/shared_prefs/application.xml 2>/dev/null
    echo "--- decoder ac3/eac3/ac4/dolby"
    grep -h -i -E 'name="[^"]*(ac3|ac4|eac3|dolby|ddp)' \
        /vendor/etc/media_codecs*.xml /odm/etc/media_codecs*.xml /system/etc/media_codecs*.xml \
        /apex/com.android.media.swcodec/etc/media_codecs*.xml 2>/dev/null
    echo "--- format output langsung (direct/offload)"
    for f in /vendor/etc/audio/sku_taro/audio_policy_configuration.xml /vendor/etc/audio_policy_configuration.xml; do
        [ -f "$f" ] || continue
        echo "# $f"
        grep -n -i -E 'mixPort name|formats=' "$f" | head -n 120
        break
    done
} > "$OUT" 2>&1

logcat -c
note "Fase 1/2: JamesDSP MENYALA. Putar video HDR sekarang, tunggu 40 detik."
sleep 40
snap "FASE 1: JamesDSP menyala" >> "$OUT" 2>&1

logcat -c
jdsp false
note "Fase 2/2: JamesDSP DIMATIKAN 25 detik. Apakah suara video keluar?"
sleep 25
snap "FASE 2: JamesDSP mati" >> "$OUT" 2>&1

jdsp true
echo >> "$OUT"
echo "--- log JamesDSP (akhir)" >> "$OUT"
tail -n 300 /data/data/james.dsp/cache/application.log >> "$OUT" 2>/dev/null
note "Selesai, JamesDSP dinyalakan lagi. Kirim Download/hdrsuara.txt"
