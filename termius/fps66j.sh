#!/system/bin/sh
# Kernel 6.6 (EvoX): fps66i menunjukkan SurfaceFlinger sendiri yang memaksa lapisan ke GPU
# (forceClientComposition=true), bukan SDM. Penyebab paling umum: ada lapisan yang meminta
# blur latar (background blur / blur region); semua lapisan di bawahnya lalu dipaksa GPU.
# Cari lapisan mana yang meminta blur/bayangan, lalu uji blur jendela dimatikan sebentar.
# Setelan blur dikembalikan di akhir.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su):
#   sh /sdcard/Download/fps66j.sh
# Hasil: /sdcard/Download/fps66j.txt

O=/sdcard/Download/fps66j.txt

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

D=/data/local/tmp/fps66j-sf.txt
snap() {
    c dumpsys SurfaceFlinger > "$D"
    t=$(sed -n '/HWC layers (top to bottom)/,/^$/p' "$D")
    echo "komposisi: CLIENT=$(echo "$t" | grep -cE '\| +CLIENT +\|') DEVICE=$(echo "$t" | grep -cE '\| +DEVICE +\|')"
    echo "-- lapisan dan forceClientComposition (3 baris sebelum tiap entri)"
    grep -B3 "forceClientComposition=" "$D" \
        | sed -E 's/(forceClientComposition=[a-z]+).*/\1/' | cut -c1-170 | head -80
}

echo "Tunggu sekitar 15 detik, tetap di layar ini."
BLUR0=$(c wm disable-blur)

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "blur jendela: $BLUR0" | tr '\n' ' '; echo
getprop | grep -iE "blur|sf\.disable|supports_background" | sort

echo "== keadaan sekarang"
snap
cp "$D" /sdcard/Download/fps66j-sf-awal.txt
echo "-- lapisan yang menyebut blur / bayangan"
grep -n -iE "blur|shadow" "$D" | grep -viE "blurRegions=\[\]|blur(Radius)?=0\b|BackgroundBlurRadius=0\b|shadowRadius=0\b|shadowLength=0" | head -80
echo "-- konteks lapisan dengan blur (5 baris sebelum)"
grep -n -iE -B5 "backgroundBlurRadius=[1-9]|blurRegions=\[[^]]|blurRadius=[1-9]|BlurRegion\{" "$D" | head -120

c wm disable-blur 1 >/dev/null
sleep 4
echo
echo "== blur jendela DIMATIKAN sementara ($(c wm disable-blur | tr '\n' ' '))"
snap
cp "$D" /sdcard/Download/fps66j-sf-blurmati.txt
echo "-- lapisan yang masih meminta blur"
grep -n -iE -B5 "backgroundBlurRadius=[1-9]|blurRegions=\[[^]]|blurRadius=[1-9]|BlurRegion\{" "$D" | head -80

case "$BLUR0" in
    *"Blur enabled: true"*) c wm disable-blur 0 >/dev/null ;;
esac
sleep 2
echo
echo "== dikembalikan: $(c wm disable-blur | tr '\n' ' ')"
} > "$O" 2>&1

rm -f "$D"
echo "selesai: $O (dump lengkap: /sdcard/Download/fps66j-sf-awal.txt dan fps66j-sf-blurmati.txt)"
