#!/system/bin/sh
# Cek kamera yang hitam atau tidak mau terbuka: keadaan layanan kamera, galat saat dibuka, dan
# berkas kamera ROM (dibandingkan dengan aslinya di repo vendor).
#
# Yang diubah hanya satu: layanan kamera dimulai ulang sebelum percobaan kedua (sama seperti saat
# HP di-restart). Tidak ada foto yang diambil, dan log aplikasi lain tidak dicatat.
#
# Jalankan di terminal MT Manager setelah `su`. Hasil: Download/kamera-cek.txt
F=/sdcard/Download/kamera-cek.txt
T=/data/local/tmp/kamera-cek
U=https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius
APP=com.android.camera
PROV=vendor.camera-provider-2-7

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi
mkdir -p "$T" /sdcard/Download

# Perintah binder gagal kalau keluarannya langsung berkas di /sdcard, dan bisa menggantung kalau
# layanan kameranya macet.
c() { timeout 12 "$@" </dev/null 2>&1 | cat; }
judul() { echo; echo "######## $*"; }
pidku() { pidof cameraserver vendor.qti.camera.provider@2.7-service_64 "$APP" 2>/dev/null; pgrep -f 'camera.provider' 2>/dev/null; }

layanan() {
    ps -A -o PID,ETIME,USER,NAME 2>/dev/null | grep -iE 'cameraserver|camera\.provider|quickcamera'
    getprop | grep -iE 'init\.svc.*camera'
}

# Sensor yang terdeteksi layanan kamera: belakang utama imx686, ultra ov8856, depan imx596, makro gc02m1.
# Nomor seri modulnya tidak ikut dicatat.
sensor() {
    getprop | grep -E 'camera\.mi\.module\.info'
    for s in rearMain rearUltra rearMacro frontMain; do
        if [ -n "$(getprop vendor.camera.sensor.$s.fuseID)" ]; then echo "$s: terbaca"; else echo "$s: TIDAK terbaca"; fi
    done
}

# Buka kamera MIUI, catat, lalu kembali ke layar utama.
coba() {
    mulai=$(date '+%m-%d %H:%M:%S.000')
    c am start -W -n "$APP/.Camera" > "$T/am"
    grep -q Error "$T/am" && c am start -W -a android.media.action.STILL_IMAGE_CAMERA >> "$T/am"
    sleep 9
    c dumpsys media.camera > "$T/dump"
    pola=$(pidku | tr ' ' '\n' | sort -u | grep -E '^[0-9]+$' | tr '\n' '|' | sed 's/|$//')
    c input keyevent KEYCODE_HOME > /dev/null
    judul "PERCOBAAN $1: membuka"
    cat "$T/am"
    judul "PERCOBAAN $1: kamera yang sedang terbuka"
    grep -iE 'Number of camera devices|is (open|closed)|Client package|Client PID|Active Camera Clients|Device status|Stream\[|State:|Frames? (produced|count)|Error|mute|Camera service events' "$T/dump" | head -60
    awk '/Camera service events log/{n=30} n-->0' "$T/dump"
    [ -s "$T/dump" ] || echo "dumpsys media.camera tidak menjawab dalam 12 detik"
    judul "PERCOBAAN $1: log"
    logcat -d -v threadtime -b main,system,crash,events -T "$mulai" 2>/dev/null > "$T/log"
    awk -v p="$pola" 'BEGIN{n=split(p,a,"|"); for(i=1;i<=n;i++) k[a[i]]=1} ($3 in k)' "$T/log" \
        | grep -viE 'location|latitude|longitude|gps|account|wifi|ssid' > "$T/proses"
    echo "-- galat dan peringatan proses kamera"
    grep -E '^[^ ]+ [^ ]+ +[0-9]+ +[0-9]+ [EWF] ' "$T/proses" | head -350
    echo "-- yang menyangkut kamera dari proses lain"
    grep -iE 'avc: *denied.*camera|camera\.provider|cameraserver|CameraService|SensorPrivacy|sensor_privacy|lowmemorykiller.*camera|init.*camera|am_(kill|crash|anr|proc_died).*camera' "$T/log" | tail -n 80
    echo "-- akhir log proses kamera"
    tail -n 120 "$T/proses"
}

{
    echo "######## ROM"
    getprop ro.mixos.version; getprop ro.build.display.id; getprop ro.build.date; getprop ro.build.version.incremental
    echo "device: $(getprop ro.product.device), SELinux: $(getenforce), nyala: $(uptime)"
    cat /proc/version
    echo "modul root: $(ls /data/adb/modules 2>/dev/null | tr '\n' ' ')"
    judul "LAYANAN"
    layanan
    judul "SENSOR SEJAK BOOT"
    sensor
    judul "SAKELAR PRIVASI KAMERA"
    c dumpsys sensor_privacy | head -40
    c cmd appops get "$APP" CAMERA
    judul "KERNEL"
    grep -iE '^(camera|cam_)' /proc/modules
    ls -lZ /vendor_dlkm/lib/modules/camera.ko /vendor/lib/modules/camera.ko 2>/dev/null
    ls -d /dev/media* /dev/v4l-subdev* 2>/dev/null | wc -l
    for v in /sys/class/video4linux/video*/name; do echo "$v: $(cat "$v")"; done 2>/dev/null | head -12
    judul "CRASH SEBELUMNYA"
    ls -lt /data/tombstones 2>/dev/null | grep -v '\.pb' | head -8
    grep -lE 'camera' /data/tombstones/tombstone_?? 2>/dev/null
    for t in $(ls -t /data/tombstones/tombstone_?? 2>/dev/null); do
        grep -qiE '(>>>|Cmdline:).*camera' "$t" && { echo "-- $t"; head -n 70 "$t"; break; }
    done
} > "$F" 2>&1

echo "1/3  Membuka kamera, tunggu sekitar 10 detik. Jangan sentuh layar..."
coba 1 >> "$F" 2>&1

echo "2/3  Layanan kamera dimulai ulang, lalu dibuka sekali lagi."
echo "     PERHATIKAN: kali ini gambarnya muncul atau tetap hitam?"
c am force-stop "$APP" > /dev/null
setprop ctl.restart "$PROV"; sleep 2; setprop ctl.restart cameraserver; sleep 5
{ judul "SETELAH DIMULAI ULANG"; layanan; sensor; } >> "$F" 2>&1
coba 2 >> "$F" 2>&1

echo "3/3  Memeriksa berkas kamera di ROM..."
{
    judul "LOG KERNEL"
    dmesg 2>/dev/null | grep -iE 'CAM_(ERR|WARN)|CAM-|cam_|camera|csiphy|cci|CAMERA_ICP|imx|ov[0-9]|s5k|eeprom' | tail -n 250
    judul "BERKAS KAMERA"
    L=$T/daftar; : > "$L"
    curl -fsSL "$U/kamera-daftar.txt" -o "$L" 2>/dev/null || /data/adb/ksu/bin/busybox wget -qO "$L" "$U/kamera-daftar.txt" 2>/dev/null
    if [ -s "$L" ]; then
        baik=0; beda=0; hilang=0
        while read -r h p; do
            [ -n "$p" ] || continue
            if [ ! -f "$p" ]; then hilang=$((hilang + 1)); echo "TIDAK ADA $p"; continue; fi
            s=$(stat -c %s "$p")
            x=$({ printf 'blob %s\0' "$s"; cat "$p"; } | sha1sum); x=${x%% *}
            if [ "$x" = "$h" ]; then baik=$((baik + 1)); else beda=$((beda + 1)); echo "BEDA $s $p"; fi
        done < "$L"
        echo "sama: $baik, beda: $beda, tidak ada: $hilang"
    else
        echo "daftar tidak bisa diunduh"
    fi
    judul "AKHIR"
} >> "$F" 2>&1
for f in am dump log proses daftar; do : > "$T/$f"; done
echo; echo "SELESAI. Kirim berkas ini: Download/kamera-cek.txt"
