#!/system/bin/sh
# Rekam keadaan audio selama satu panggilan telepon: loudspeaker pelan, musik ikut terdengar/dobel
# saat telepon diangkat. Hanya membaca: tidak mengubah setelan dan tidak menghapus berkas. Nomor
# telepon disamarkan. Berkas kerja ada di /data/local/tmp/telpon-cek dan ditimpa tiap dijalankan.
#
# Jalankan di terminal MT Manager setelah `su`. Hasil: /sdcard/Download/telpon-cek.txt
SELF="$0"
T=/data/local/tmp/telpon-cek
OUT=/sdcard/Download/telpon-cek.txt
MAKS=420          # detik, batas menunggu telepon

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi

notif() {
    cmd notification post -t "Cek telepon" telpon_cek "$1" >/dev/null 2>&1
}

if [ "$1" != jalan ]; then
    if [ -f "$T/pid" ] && kill -0 "$(cat "$T/pid" 2>/dev/null)" 2>/dev/null; then
        echo "Perekam masih berjalan. Lanjutkan saja telepon ujinya."; exit 0
    fi
    mkdir -p "$T" || { echo "Gagal membuat $T"; exit 1; }
    # Tidak ada yang dihapus: berkas kerja lama cukup dikosongkan.
    for f in a f r l h log d0 semua; do : > "$T/$f"; done
    : > "$OUT"
    cp "$SELF" "$T/s.sh" || { echo "Gagal menyalin skrip"; exit 1; }
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$T/s.sh" jalan >/dev/null 2>&1 </dev/null &
    else
        nohup sh "$T/s.sh" jalan >/dev/null 2>&1 </dev/null &
    fi
    echo "Perekam menyala. Sekarang:"
    echo " 1. Putar musik lewat speaker."
    echo " 2. Minta teman menelepon. Biarkan berdering 5 detik, lalu angkat."
    echo " 3. Diam 10 detik (suara di earpiece)."
    echo " 4. Tekan loudspeaker, volume dinaikkan sampai penuh, tunggu 10 detik."
    echo " 5. Tutup telepon."
    echo "Tunggu notifikasi 'Cek telepon: selesai', lalu kirim Download/telpon-cek.txt"
    exit 0
fi

echo $$ > "$T/pid"
samar() { sed -E 's/\+?[0-9]([ -]?[0-9]){8,}/<angka>/g; s/(tel|sip):[^ ,;"]*/\1:<nomor>/g'; }
mode() {
    m0=$(dumpsys media.audio_policy 2>/dev/null | grep -m1 -i 'phone state' | sed 's/.*: *//')
    [ -n "$m0" ] || m0=$(dumpsys audio 2>/dev/null | grep -m1 'Actual mode' | sed 's/.*= *//')
    echo "$m0"
}

ringkas() {   # ringkas <judul>
    {
        echo; echo "######## $(date '+%H:%M:%S') $1"
        echo "-- mode: $(mode)"
        dumpsys audio 2>/dev/null > "$T/a"
        grep -iE 'communication device|Requested mode|Actual mode|mode \(internal|speakerphone' "$T/a" | head -20
        for s in STREAM_VOICE_CALL STREAM_MUSIC STREAM_RING STREAM_BLUETOOTH_SCO; do
            grep -A9 -- "- $s" "$T/a" | head -10
        done
        echo "-- fokus audio"
        sed -n '/Audio Focus stack entries/,/^$/p;/[Mm]ulti.*[Ff]ocus/,/^$/p' "$T/a" | head -40
        echo "-- pemutar"
        grep -E 'AudioPlaybackConfiguration|muted players|mutedState' "$T/a" | tail -30
        echo "-- keluaran aktif"
        dumpsys media.audio_flinger 2>/dev/null > "$T/f"
        grep -E '^(Output|MMAP|Input) thread|Standby:|Output devices|Output device|Tracks of which|Tracks? are|[0-9]+ Effect Chains|Effect ID|Session Id|In buffer.*session|jamesdsp|JamesDSP' "$T/f" | head -120
        echo "-- patch"
        sed -n '/[Pp]atches/,$p' "$T/f" | head -30
    } >> "$T/r" 2>&1
}
lengkap() {   # lengkap <judul>
    { echo; echo "######## LENGKAP $(date '+%H:%M:%S') $1"
      echo "==== media.audio_policy"; dumpsys media.audio_policy 2>/dev/null | head -c 180000
      echo "==== media.audio_flinger"; head -c 260000 "$T/f"; } >> "$T/l" 2>&1
}

{
    echo "Cek telepon $(date)"
    getprop ro.build.display.id; getprop ro.build.version.incremental; uname -r
    echo "-- setelan"
    for k in multi_audio_focus_enabled show_app_volume; do echo "$k=$(settings get system $k 2>/dev/null)"; done
    getprop | grep -iE 'vc_call|voice|media_vol|audio\.(spatial|deep|offload)|fluence|vendor\.audio\.feature' | samar
    echo "-- berkas"
    ls -l /vendor/firmware/ 2>/dev/null | grep -iE 'music\.txt|handfree|handset|cs35l41'
    ls -l /vendor/etc/acdbdata/*/ 2>/dev/null
    md5sum /vendor/etc/audio/sku_taro/mixer_paths_waipio_mtp.xml /vendor/etc/audio/sku_taro/resourcemanager_waipio_mtp.xml /vendor/etc/audio_effects.xml 2>/dev/null
    ls /data/adb/modules 2>/dev/null | sed 's/^/modul: /'
} > "$T/h" 2>&1

logcat -v threadtime -b main,system,crash -T 1 > "$T/log" 2>/dev/null &
LP=$!
dmesg 2>/dev/null | tail -n 1 > "$T/d0"

ringkas "sebelum telepon"
lama=$(mode); mulai=$(date +%s); panggil=0; n=0; sepi=0
while [ $(($(date +%s) - mulai)) -lt $MAKS ]; do
    m=$(mode)
    if [ "$m" != "$lama" ]; then
        ringkas "mode berubah: $lama -> $m"; lengkap "$m"; lama="$m"
    fi
    case "$m" in
        *IN_CALL*|*IN_COMMUNICATION*)
            panggil=1; sepi=0; n=$((n + 1))
            [ $((n % 3)) = 0 ] && ringkas "selama panggilan ($n)"
            [ $((n % 9)) = 0 ] && [ $n -lt 40 ] && lengkap "selama panggilan ($n)" ;;
        *) [ $panggil = 1 ] && sepi=$((sepi + 1)); [ $sepi -ge 4 ] && break ;;
    esac
    sleep 1
done
ringkas "sesudah telepon"
kill $LP 2>/dev/null

{
    cat "$T/h" "$T/r"
    echo; echo "######## LOG KERNEL (speaker)"
    dmesg 2>/dev/null | grep -iE 'cs35l41|wm_adsp|q6apm|spf|asoc|audio' | tail -n 200
    echo; echo "######## LOG AUDIO"
    grep -iE 'audio|PAL|AGM|ACDB|GSL|SessionAlsa|SessionAR|ResourceManager|StreamPCM|jamesdsp|MediaFocus|CallAudio|soundtrigger|tinyalsa|mixer' "$T/log" | grep -viE 'chatty|GED|SurfaceFlinger' | samar | tail -n 6000
    cat "$T/l" 2>/dev/null
} > "$T/semua" 2>&1
cat "$T/semua" | cat > "$OUT"
if [ $panggil = 1 ]; then
    notif "Selesai. Kirim Download/telpon-cek.txt"
else
    notif "Tidak ada telepon terdeteksi, jalankan lagi."
fi
: > "$T/pid"
