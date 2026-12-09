#!/system/bin/sh
# Kernel 6.6 (EvoX): fps66l menunjukkan SDM menolak SEMUA lapisan dengan
# "QoS validation failed" (clock dihitung tak terhingga, bandwidth 0), jadi semua
# komposisi jatuh ke GPU. Penyebabnya libdisplayqos.so (blob parrot 6.6 dari
# vendor sm8450-common cupid-development): fungsi QOSParserImpl::DetermineXML hanya
# mengenal versi DPU 0x80050000 (cape/SM8475, hasil tambalan blob_fixup) untuk
# DPU8__.xml. Ingres = waipio (SM8450) = DPU 8.1.0 = 0x80010000, jadi XML tidak
# ditemukan dan perhitungan QoS gagal.
#
# Uji SEMENTARA (hilang sendiri setelah reboot, partisi vendor tidak diubah):
#   jalan ke-1: salin libdisplayqos.so ke /data/local/tmp, ganti 1 instruksi
#               (mov w8,#0x80050000 -> versi DPU HP ini), bind mount di atas file
#               aslinya, lalu mulai ulang composer (tampilan restart beberapa detik).
#   jalan ke-2: (perintah yang sama) ukur ulang komposisi dan frame seperti fps66k.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66n.sh
# Hasil: /sdcard/Download/fps66n.txt (jalan ke-1) dan /sdcard/Download/fps66n-2.txt (jalan ke-2)

LIB=/vendor/lib64/libdisplayqos.so
OFF=$((0x14218))
SHA_ASLI=f343cea67a30e7417e26d6e7048ca5bcf1c0e839
BYTE_ASLI=a800b052
D=/data/local/tmp/hwcqos
F=$D/libdisplayqos.so
O1=/sdcard/Download/fps66n.txt
O2=/sdcard/Download/fps66n-2.txt
BB=/data/adb/ksu/bin/busybox

if [ "$(id -u)" != 0 ]; then
    echo "Belum root. Ketik su dulu (izinkan di KernelSU), lalu jalankan lagi perintahnya."
    exit 1
fi
if ! service check window 2>/dev/null | grep -q ": found"; then
    echo "Layanan sistem (window) tidak bisa dijangkau dari terminal ini."
    echo "Tutup sesi terminal, buka sesi baru, ketik su, lalu jalankan lagi."
    exit 1
fi

# perintah binder (settings/dumpsys/cmd) gagal kalau stdout langsung file di /sdcard
c() { "$@" </dev/null 2>&1 | cat; }
vib() {
    n=$1
    while [ $n -gt 0 ]; do
        cmd vibrator_manager synced -f oneshot 250 </dev/null >/dev/null 2>&1 \
            || cmd vibrator_manager synced oneshot 250 </dev/null >/dev/null 2>&1
        sleep 0.6
        n=$((n - 1))
    done
}
qs() { vndservice call display.qservice 15 i32 0 i32 "$1" i32 "$2" </dev/null 2>&1 | cat; }
b4() { od -A n -t x1 -j $OFF -N 4 "$1" 2>/dev/null | tr -d ' \n'; }
pf() { if [ -x $BB ]; then $BB printf "$@"; else printf "$@"; fi; }

# jalankan di mount namespace init (tempat composer berjalan). Tidak ada opsi
# bergaris (-x) setelah nama perintah: nsenter toybox ikut membacanya sebagai opsinya.
if nsenter -t 1 -m true 2>/dev/null; then
    NSE="nsenter -t 1 -m"
elif $BB nsenter -t 1 -m true 2>/dev/null; then
    NSE="$BB nsenter -t 1 -m"
else
    NSE=""
fi

restart_composer() {
    svc=$(getprop | sed -n 's/^\[init\.svc\.\([^]]*composer[^]]*\)\]: \[running\]$/\1/p' | head -1)
    sync
    if [ -n "$svc" ]; then
        setprop ctl.restart "$svc"
    else
        kill $(pidof vendor.qti.hardware.display.composer-service)
    fi
}

if grep -q " $LIB " /proc/1/mountinfo 2>/dev/null; then
    ###################################################################### jalan ke-2
    echo "Lib QoS tambalan aktif. Uji komposisi + frame (sekitar 30 detik), blur dimatikan sementara."
    echo " 1. Dalam 5 detik pindah ke layar utama (keyboard tertutup)."
    echo " 2. HP bergetar 1x: geser halaman layar utama kiri-kanan dan buka-tutup laci"
    echo "    aplikasi, terus sampai HP bergetar 2x (sekitar 20 detik). Jangan buka Recents."
    echo " 3. Kembali ke sini dan tunggu tulisan selesai."
    BLUR0=$(c wm disable-blur)
    c wm disable-blur 1 >/dev/null
    sleep 5
    CP=$(pidof vendor.qti.hardware.display.composer-service)
    {
    echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
    echo "lib terlihat composer: byte $(b4 $LIB) (asli $BYTE_ASLI)"
    echo "mount: $(grep " $LIB " /proc/1/mountinfo | cut -d' ' -f4-6)"
    echo "composer pid: $CP, jalan sejak $(ps -o ETIME= -p "$CP" 2>/dev/null | tr -d ' ')"
    echo "== log QoS sejak composer mulai"
    logcat -b all -d 2>/dev/null | grep -iE "QOSParser|QoSImpl::Init|DetermineXML|hw version" | tail -15 | cut -c1-220
    } > "$O2" 2>&1
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
    dumpsys gfxinfo com.android.launcher3 reset >/dev/null 2>&1
    K0=$(cut -d' ' -f1 /proc/uptime)
    vib 1
    sleep 8
    c dumpsys SurfaceFlinger > /data/local/tmp/fps66n-sf.txt
    sleep 7
    {
    echo "== permintaan SurfaceFlinger / hasil HWC (DEVICE/DEVICE = dirakit hardware)"
    sed -n '/------------HWC----------------/,/---------client target/p' /data/local/tmp/fps66n-sf.txt \
        | grep "composition:" | sed -E 's/ +/ /g; s/ alpha:.*//' | cut -c1-150
    echo "== tabel SDM"
    sed -n '/------------SDM----------------/,/Color Sampling/p' /data/local/tmp/fps66n-sf.txt \
        | grep -E "^\| +[0-9 ]+\||^\| +\| " | cut -c1-150
    echo "== timestats (bandingkan: fps66k clientCompositionFrames = totalFrames)"
    c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 \
        | grep -E "^(totalFrames|missedFrames|clientCompositionFrames|clientCompositionReusedFrames|compositionStrategyChanges|refreshRateSwitches|[0-9]+fps =|displayRefreshRate|totalTimelineFrames|jankyFrames|sf[A-Za-z]*JankyFrames|averageRenderEngineTiming|averageFrameDuration)"
    echo "== frame launcher"
    c dumpsys gfxinfo com.android.launcher3 | grep -E "Total frames|Janky frames:|90th percentile|99th percentile"
    } >> "$O2" 2>&1
    dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
    # 4 detik log debug SDM (gerakan masih berjalan)
    T0=$(date '+%m-%d %H:%M:%S.000')
    qs 1 2 >/dev/null
    sleep 4
    qs 0 0 >/dev/null
    vib 2
    sleep 1
    S=/data/local/tmp/fps66n-sdm.txt
    logcat -b all -d -v threadtime -T "$T0" 2>/dev/null \
        | awk -v p="$CP" '$3 == p' | grep -vE "ToneMappingCore|HdrAlgorithm::SetXMLParameters" > "$S"
    {
    echo "== log debug SDM 4 detik ($(wc -l < "$S") baris)"
    echo "QoS validation failed : $(grep -c "QoS validation failed" "$S")"
    echo "Must split CLK        : $(grep -c "Must split layer\[[0-9]*\] CLK" "$S")"
    echo "Unified with GPU      : $(grep -c "Unified with GPU target" "$S")"
    grep -m3 "current_clk" "$S" | sed -E 's/^[0-9-]+ [0-9:.]+ +[0-9]+ +[0-9]+ //' | cut -c1-200
    grep -m3 "SetupAtomic: Commit::Peripheral" "$S" | sed -E 's/^[0-9-]+ [0-9:.]+ +[0-9]+ +[0-9]+ //' | cut -c1-260
    grep -E "PrecheckImpl::Validate|StrategyImpl::|ResourceImpl::(Acquire|Config|MarkSplit)" "$S" \
        | sed -E 's/^[0-9-]+ [0-9:.]+ +[0-9]+ +[0-9]+ //' | sort | uniq -c | sort -rn | head -15 | cut -c1-200
    echo "== error driver layar (dmesg) selama uji"
    dmesg 2>/dev/null | sed -n 's/^\[ *\([0-9][0-9]*\.[0-9]*\)\].*/\1 &/p' | awk -v t0="$K0" '$1+0 >= t0+0' \
        | cut -d' ' -f2- | grep -iE "underrun|sde.*(err|fail|timeout)|pp_done|frame.?done|dsi.*err|mdp.*err" | tail -30
    } >> "$O2" 2>&1
    case "$BLUR0" in
        *"Blur enabled: true"*) c wm disable-blur 0 >/dev/null ;;
    esac
    echo "== dikembalikan: blur $(c wm disable-blur | tr '\n' ' ')" >> "$O2"
    rm -f /data/local/tmp/fps66n-sf.txt
    echo "selesai: $O2"
    echo "Lib tambalan masih aktif sampai HP di-reboot (reboot = kembali ke lib asli)."
    exit 0
fi

###################################################################### jalan ke-1
{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "== bukti versi DPU"
dmesg 2>/dev/null | grep -o "sde hardware revision:0x[0-9a-fA-F]*" | tail -1
logcat -b all -d 2>/dev/null | grep -iE "Could not determine the XML|Could not parse XML for hw_version|QOSParser" | tail -5 | cut -c1-220
} > "$O1" 2>&1

REV=$(dmesg 2>/dev/null | sed -n 's/.*sde hardware revision:0x\([0-9a-fA-F]*\).*/\1/p' | tail -1)
SUMBER="dmesg"
if [ -z "$REV" ]; then
    REV=$(logcat -b all -d 2>/dev/null | sed -n 's/.*Could not determine the XML for hw version \([0-9a-fA-F]*\).*/\1/p' | tail -1)
    SUMBER="logcat"
fi
if [ -z "$REV" ]; then
    REV=80010000
    SUMBER="perkiraan (driver: waipio = SDE 8.1.0)"
fi
REV=$(echo "$REV" | tr 'A-F' 'a-f')
while [ ${#REV} -lt 8 ]; do REV="0$REV"; done
HI=${REV%????}
LO=${REV#????}

SHA=$(sha1sum "$LIB" 2>/dev/null | cut -d' ' -f1)
BA=$(b4 "$LIB")
{
echo "versi DPU dipakai: 0x$REV (sumber: $SUMBER)"
echo "lib asli: sha1 $SHA, byte di 0x14218: $BA"
echo "konteks: $(ls -Z "$LIB" 2>&1)"
echo "nsenter: ${NSE:-tidak ada}"
} >> "$O1" 2>&1

gagal() { echo "BATAL: $1" | tee -a "$O1"; exit 1; }
[ "$SHA" = "$SHA_ASLI" ] || gagal "libdisplayqos.so berbeda dari yang dianalisis (sha1 $SHA). Kirim fps66n.txt."
[ "$BA" = "$BYTE_ASLI" ] || gagal "byte di 0x14218 bukan $BYTE_ASLI. Kirim fps66n.txt."
[ "$LO" = "0000" ] || gagal "versi DPU 0x$REV punya step bukan 0, butuh tambalan 2 instruksi. Kirim fps66n.txt."
[ "$HI" != "8005" ] || gagal "versi DPU memang 0x80050000, berarti penyebabnya bukan ini. Kirim fps66n.txt."
[ -n "$NSE" ] || gagal "nsenter tidak tersedia."

# mov w8, #0xHHHH, lsl #16  ->  0x52A00008 | (HHHH << 5), little endian
INS=$(( 0x52A00008 | (0x$HI << 5) ))
B0=$((INS & 255)); B1=$(((INS >> 8) & 255)); B2=$(((INS >> 16) & 255)); B3=$(((INS >> 24) & 255))
BARU=$(pf '%02x%02x%02x%02x' $B0 $B1 $B2 $B3)

mkdir -p "$D"
cp "$LIB" "$F" || gagal "gagal menyalin lib."
pf "\\$(pf %03o $B0)\\$(pf %03o $B1)\\$(pf %03o $B2)\\$(pf %03o $B3)" \
    | dd of="$F" bs=1 seek=$OFF conv=notrunc 2>/dev/null
[ "$(b4 "$F")" = "$BARU" ] || gagal "tambalan tidak tertulis benar (dapat $(b4 "$F"), harus $BARU)."
CTX=$(ls -Z "$LIB" | awk '{print $1}')
chown root:root "$F"
chmod 644 "$F"
chcon "$CTX" "$F" || gagal "chcon $CTX gagal."
cat > "$D/pasang.sh" <<'EOS'
# dijalankan lewat nsenter di namespace init: $1 salinan, $2 lib asli, $3 offset
mount -o bind "$1" "$2" || exit 1
od -A n -t x1 -j "$3" -N 4 "$2" | tr -d ' \n'
EOS
LIHAT=$($NSE sh "$D/pasang.sh" "$F" "$LIB" "$OFF" 2>>"$O1") || gagal "bind mount gagal (detail di $O1)."
{
echo "tambalan: $BA -> $BARU (mov w8,#0x$REV), sha1 baru $(sha1sum "$F" | cut -d' ' -f1)"
echo "konteks salinan: $(ls -Z "$F" 2>&1)"
echo "dilihat dari namespace init: $LIHAT"
echo "mount: $(grep " $LIB " /proc/1/mountinfo | cut -d' ' -f4-6)"
} >> "$O1" 2>&1
[ "$LIHAT" = "$BARU" ] || gagal "composer belum melihat lib tambalan."

echo "Lib tambalan terpasang (sementara, sampai reboot). Detail: $O1"
echo
echo "Sekarang composer dimulai ulang: layar hitam beberapa detik lalu tampil"
echo "lagi seperti baru menyala, dan terminal ini ikut tertutup. Itu normal."
echo "Setelah layar kembali: buka MT Manager, terminal, ketik su, lalu jalankan"
echo "perintah yang SAMA lagi untuk jalan ke-2 (pengukuran)."
echo "Kalau layar aneh/hitam terus: tahan tombol power sampai HP restart,"
echo "semuanya kembali seperti semula."
echo
echo "Mulai ulang dalam 10 detik..."
sleep 10
restart_composer
