#!/system/bin/sh
# Rekam keadaan audio selama satu panggilan telepon: loudspeaker pelan, musik ikut terdengar/dobel
# saat telepon diangkat. Hanya membaca: tidak mengubah setelan dan tidak menghapus berkas. Nomor
# telepon disamarkan. Berkas kerja ada di /data/local/tmp/telpon-cek dan ditimpa tiap dijalankan.
#
# Jalankan di terminal MT Manager setelah `su`. Layar terminal menunjukkan keadaannya, dan berkas
# hasil Download/telpon-hasil-<jam>.txt baru muncul kalau rekaman sudah lengkap.
# Dijalankan lagi saat perekam masih hidup = melihat keadaannya. Kalau perekam terhenti di tengah
# jalan, dijalankan lagi = menyusun hasil dari potongan yang sudah terekam.
SELF="$0"
T=/data/local/tmp/telpon-cek
DL=/sdcard/Download
MAKS=900          # detik, batas menunggu telepon

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi

samar() { sed -E 's/\+?[0-9]([ -]?[0-9]){8,}/<angka>/g; s/(tel|sip):[^ ,;"]*/\1:<nomor>/g'; }
hidup() {
    p0=$(cat "$T/pid" 2>/dev/null)
    [ -n "$p0" ] && grep -q telpon-cek "/proc/$p0/cmdline" 2>/dev/null
}
ada_panggilan() { grep -qE '^-- mode: .*IN_C(ALL|OMMUNICATION)' "$T/r" 2>/dev/null; }

susun() {   # gabungkan potongan rekaman menjadi satu berkas di Download
    {
        cat "$T/h" "$T/r"
        echo; echo "######## APLIKASI PEMUTAR (uid)"
        for u in $(grep -oE 'u/pid:[0-9]+' "$T/r" | sed 's/.*://' | sort -u); do
            echo "$u $(cmd package list packages --uid "$u" 2>/dev/null | head -3 | tr '\n' ' ')"
        done
        echo; echo "######## LOG KERNEL (speaker)"
        dmesg 2>/dev/null | grep -iE 'cs35l41|wm_adsp|q6apm|spf|asoc|audio' | tail -n 200
        echo; echo "######## LOG AUDIO"
        grep -iE 'audio|PAL|AGM|ACDB|GSL|SessionAlsa|SessionAR|ResourceManager|StreamPCM|jamesdsp|MediaFocus|CallAudio|soundtrigger|tinyalsa|mixer' "$T/log" | grep -viE 'chatty|GED|SurfaceFlinger' | samar | tail -n 6000
        cat "$T/l" 2>/dev/null
        echo; echo "######## AKHIR"
    } > "$T/semua" 2>&1
    HASIL="telpon-hasil-$(date +%H%M%S).txt"
    cat "$T/semua" > "$DL/$HASIL"
    [ -s "$DL/$HASIL" ] || return 1
    echo "$HASIL" > "$T/sudah"; echo 1 > "$T/baru"   # baru = belum ditunjukkan di terminal
}

if [ "$1" != jalan ]; then
    pantau() {   # tampilkan keadaan perekam sampai selesai
        s0=
        while hidup; do
            s1=$(cat "$T/st" 2>/dev/null); [ -n "$s1" ] || s1="Perekam menunggu telepon."
            [ "$s1" != "$s0" ] && { echo "$(date +%H:%M:%S) $s1"; s0=$s1; }
            sleep 1
        done
    }
    selesai() {
        : > "$T/baru"
        echo; echo "SELESAI. Kirim berkas ini: Download/$(cat "$T/sudah")"; exit 0
    }
    if hidup; then echo "Perekam sudah berjalan, lanjutkan saja telepon ujinya."; pantau; fi
    if [ "$1" != baru ] && [ ! -s "$T/sudah" ] && ada_panggilan; then
        echo "Ada rekaman panggilan yang belum disusun, sedang disusun..."
        susun && selesai
        echo "Gagal menulis ke Download."; exit 1
    fi
    [ "$1" != baru ] && [ -s "$T/sudah" ] && [ -s "$T/baru" ] && selesai

    mkdir -p "$T" || { echo "Gagal membuat $T"; exit 1; }
    # Tidak ada yang dihapus: berkas kerja lama cukup dikosongkan.
    for f in a f r l h log semua st sudah baru pid; do : > "$T/$f"; done
    cp "$SELF" "$T/s.sh" || { echo "Gagal menyalin skrip"; exit 1; }
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$T/s.sh" jalan >/dev/null 2>&1 </dev/null &
    else
        nohup sh "$T/s.sh" jalan >/dev/null 2>&1 </dev/null &
    fi
    n=0; while ! hidup && [ $n -lt 10 ]; do sleep 1; n=$((n + 1)); done
    hidup || { echo "Perekam gagal menyala."; exit 1; }
    echo "Perekam menyala. Jangan tutup terminal ini, cukup pindah aplikasi."
    echo " 1. Putar musik lewat speaker."
    echo " 2. Minta teman menelepon. Biarkan berdering 5 detik, lalu angkat."
    echo " 3. Diam 10 detik (suara di earpiece)."
    echo " 4. Tekan loudspeaker, volume dinaikkan sampai penuh, tunggu 10 detik."
    echo " 5. Tutup telepon, lalu kembali ke terminal ini sampai muncul SELESAI."
    echo
    pantau
    [ -s "$T/sudah" ] && selesai
    if ada_panggilan; then susun && selesai; fi
    echo; echo "Belum ada telepon yang terekam. Jalankan lagi perintahnya."
    exit 1
fi

# ---- bagian latar belakang ----
echo $$ > "$T/pid"
st() { echo "$1" > "$T/st"; }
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
        echo "-- pcm yang berjalan"
        grep -l RUNNING /proc/asound/card*/pcm*/sub*/status 2>/dev/null
    } >> "$T/r" 2>&1
}
lengkap() {   # lengkap <judul>
    { echo; echo "######## LENGKAP $(date '+%H:%M:%S') $1"
      echo "==== media.audio_policy"; dumpsys media.audio_policy 2>/dev/null | head -c 180000
      echo "==== media.audio_flinger"; head -c 260000 "$T/f"
      if command -v tinymix >/dev/null 2>&1; then
          echo "==== mixer amplifier"
          { timeout 8 tinymix || timeout 8 tinymix contents; } 2>/dev/null | grep -E '[[:space:]](TL|TH|BL|BH|TR|BR|RCV|SPK)[[:space:]]' | cut -c1-200 | head -400
      fi; } >> "$T/l" 2>&1
}

st "Perekam menunggu telepon."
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

ringkas "sebelum telepon"
lama=$(mode); mulai=$(date +%s); panggil=0; n=0; sepi=0
while [ $(($(date +%s) - mulai)) -lt $MAKS ]; do
    m=$(mode)
    if [ "$m" != "$lama" ]; then
        ringkas "mode berubah: $lama -> $m"; lengkap "$m"; lama="$m"
    fi
    case "$m" in
        *IN_CALL*|*IN_COMMUNICATION*)
            [ $panggil = 1 ] || st "Telepon terekam. Tutup telepon kalau sudah selesai menguji."
            panggil=1; sepi=0; n=$((n + 1))
            [ $((n % 3)) = 0 ] && ringkas "selama panggilan ($n)"
            [ $((n % 9)) = 0 ] && [ $n -lt 40 ] && lengkap "selama panggilan ($n)" ;;
        *RINGTONE*) st "Telepon berdering." ;;
        *) [ $panggil = 1 ] && sepi=$((sepi + 1)); [ $sepi -ge 4 ] && break ;;
    esac
    sleep 1
done
st "Menyusun hasil, tunggu sebentar."
ringkas "sesudah telepon"
kill $LP 2>/dev/null
[ $panggil = 1 ] && susun
: > "$T/pid"
