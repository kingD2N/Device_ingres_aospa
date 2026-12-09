#!/system/bin/sh
# Kernel 6.6 (EvoX): semua lapisan tetap CLIENT walau dekorasi layar dimatikan (fps66h).
# Dugaan berikutnya: transformasi warna (Night Light, saturasi mode warna, LiveDisplay,
# koreksi warna) yang gagal dipasang di hardware layar membuat SDM memaksa semua lapisan
# ke GPU. Rekam semua transformasi warna yang aktif, lalu uji Night Light mati vs menyala
# sebentar sambil mencatat jenis komposisi dan log composer. Setelan dikembalikan di akhir.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66i.sh
# Hasil: /sdcard/Download/fps66i.txt

O=/sdcard/Download/fps66i.txt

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

comp() {
    t=$(c dumpsys SurfaceFlinger | sed -n '/HWC layers (top to bottom)/,/^$/p')
    echo "CLIENT=$(echo "$t" | grep -cE '\| +CLIENT +\|') DEVICE=$(echo "$t" | grep -cE '\| +DEVICE +\|') lainnya=$(echo "$t" | grep -E '^ +[0-9]+ \|' | grep -vcE '\| +(CLIENT|DEVICE) +\|')"
}

echo "Tunggu sekitar 20 detik, tetap di layar ini. Warna layar akan berubah"
echo "sebentar (Night Light dinyalakan/dimatikan), lalu kembali seperti semula."

T0=$(date '+%m-%d %H:%M:%S.000')
NL=$(c settings get secure night_display_activated)

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "== setelan warna"
for k in night_display_activated night_display_auto_mode accessibility_display_daltonizer_enabled \
         accessibility_display_daltonizer accessibility_display_inversion_enabled \
         reduce_bright_colors_activated reduce_bright_colors_level display_white_balance_enabled; do
    echo "secure $k=$(c settings get secure $k)"
done
for k in display_color_mode display_color_mode_vendor_hint; do
    echo "system $k=$(c settings get system $k)"
done
c settings list system | grep -iE "display_|livedisplay|color|picture|temperature|dolby|vision" | sort | head -40
c settings list secure | grep -iE "livedisplay|color_|picture|temperature|extra_dim|dolby|vision" | sort | head -40
getprop | grep -iE "sf\.color|saturation|native_mode|color_mode|vendor\.display\.[a-z_]*(color|qdcm|dpps|pcc)|dolby" | sort

echo "== color_display"
c dumpsys color_display | head -70

echo "== SurfaceFlinger: warna"
c dumpsys SurfaceFlinger | grep -iE "color ?(matrix|transform)|saturation|colorMode|ColorMode:|dataspace.*display|renderIntent|Display color" | head -40

echo "== komposisi sekarang (Night Light asli: $NL)"
comp

c settings put secure night_display_activated 0
sleep 4
echo "== Night Light MATI"
comp
c dumpsys SurfaceFlinger | grep -iE "color ?(matrix|transform)" | head -6

c settings put secure night_display_activated 1
sleep 5
echo "== Night Light MENYALA"
comp
c dumpsys SurfaceFlinger | grep -iE "color ?(matrix|transform)" | head -6

c settings put secure night_display_activated "${NL:-0}"
sleep 3
echo "== dikembalikan: night_display_activated=$(c settings get secure night_display_activated)"
comp

echo "== log composer selama uji"
CP=$(pidof vendor.qti.hardware.display.composer-service)
logcat -b all -d -v threadtime -T "$T0" 2>/dev/null \
    | awk -v p="$CP" '$3 == p || /SDM|HWC|ColorManager|color_mgr|qdcm|snapdragoncolor|ColorTransform|color transform|Forcing GPU|GPU comp/' \
    | grep -v "auditd" | tail -120
echo "== avc composer"
dmesg 2>/dev/null | grep "avc: denied" | grep -iE "composer|hal_graphics|qdcm|display" | tail -20
} > "$O" 2>&1

echo "selesai: $O"
