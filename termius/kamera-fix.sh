#!/system/bin/sh
# Memulihkan kamera yang hitam karena satu berkas data sensor kamera depan (IMX596) rusak di ROM.
# Berkas aslinya diambil dari repo vendor, dicocokkan sidik jarinya, lalu dipasang DI ATAS berkas yang
# rusak (partisi vendor tidak ditulis). Diulang sendiri tiap HP menyala, dan berhenti sendiri begitu
# ROM yang terpasang sudah berisi berkas yang benar.
#
# Jalankan di terminal MT Manager setelah `su`:
#   sh kamera-fix.sh          pasang
#   sh kamera-fix.sh lepas    kembalikan seperti semula
# Hasil: Download/kamera-fix.txt
N=com.qti.sensormodule.ingres_sunny_imx596_front.bin
P=/vendor/lib64/camera/$N
SHA=b23210c4303d204d27c19e50ad37cfb4f36df0d949da721b5eae97de07990852
URL=https://raw.githubusercontent.com/kingD2N/proprietary_vendor_xiaomi_ingres/lineage-24.0-a17/proprietary$P
D=/data/adb/ingres-kamera
B=/data/adb/post-fs-data.d/ingres-kamera.sh
F=/sdcard/Download/kamera-fix.txt
PROV=vendor.camera-provider-2-7

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi
sidik() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
catat() { echo "$*"; echo "$*" >> "$F"; }
# Dijalankan di ruang mount milik init, supaya layanan kamera ikut melihatnya.
global() { nsenter -t 1 -m sh "$@"; }
mulai_ulang() { setprop ctl.restart "$PROV"; sleep 3; setprop ctl.restart cameraserver; sleep 6; }
jumlah() { timeout 12 dumpsys media.camera </dev/null 2>/dev/null | cat | sed -n 's/^Number of camera devices: *//p' | head -n 1; }

mkdir -p "$D" /data/adb/post-fs-data.d /sdcard/Download
: > "$F"
catat "ROM: $(getprop ro.mixos.version) $(getprop ro.build.date)"

cat > "$D/lepas.sh" <<X
umount "$P"
X
if [ "$1" = lepas ]; then
    [ -f "$B" ] && chmod 644 "$B"
    global "$D/lepas.sh"; mulai_ulang
    catat "Sudah dilepas. Kamera terbaca: $(jumlah)"; exit 0
fi

if [ ! -f "$P" ]; then catat "Berkas $N tidak ada di ROM ini. Tidak ada yang diubah."; exit 1; fi
if [ "$(sidik "$P")" = "$SHA" ]; then
    catat "Berkas sensor kamera sudah benar. Kamera terbaca: $(jumlah)"; exit 0
fi

# Rusaknya di penyimpanan atau hanya di memori? Baca ulang dari penyimpanan.
sync; echo 3 > /proc/sys/vm/drop_caches
if [ "$(sidik "$P")" = "$SHA" ]; then
    catat "Rusaknya hanya di memori, di penyimpanan benar."; mulai_ulang
    catat "Kamera terbaca: $(jumlah)"; exit 0
fi

echo "Mengambil berkas aslinya..."
curl -fsSL "$URL" -o "$D/$N" 2>/dev/null || /data/adb/ksu/bin/busybox wget -qO "$D/$N" "$URL" 2>/dev/null
if [ "$(sidik "$D/$N")" != "$SHA" ]; then
    catat "Berkas asli gagal diunduh atau tidak utuh. Tidak ada yang diubah, coba lagi."; exit 1
fi

# Pola kerusakannya, untuk mencari di mana rusaknya
{
    grep ' /vendor ' /proc/mounts
    ls -l "$P"
    cmp -l "$P" "$D/$N" > "$D/beda.txt" 2>/dev/null
    echo "byte berbeda: $(wc -l < "$D/beda.txt")"
    head -n 12 "$D/beda.txt"; echo ...; tail -n 4 "$D/beda.txt"
} >> "$F" 2>&1

cat > "$B" <<X
#!/system/bin/sh
# Dibuat kamera-fix.sh (kingD2N). Aman dihapus kalau ROM-nya sudah diganti.
P=$P
A=$D/$N
S=$SHA
s() { sha256sum "\$1" 2>/dev/null | cut -d' ' -f1; }
[ -f "\$P" ] || exit 0
[ "\$(s "\$P")" = "\$S" ] && exit 0
[ "\$(s "\$A")" = "\$S" ] || exit 0
chown 0:0 "\$A"; chmod 644 "\$A"; chcon u:object_r:vendor_file:s0 "\$A"
mount --bind "\$A" "\$P"
X
chmod 755 "$B"
global "$B"
cat > "$D/cek.sh" <<X
sha256sum "$P"
X
if [ "$(global "$D/cek.sh" 2>/dev/null | cut -d' ' -f1)" != "$SHA" ]; then
    catat "Berkas asli belum terpasang di atas yang rusak. Kirim berkas hasilnya."; exit 1
fi
echo "Berkas terpasang, layanan kamera dimulai ulang..."
mulai_ulang
n=$(jumlah)
catat "layanan: $(getprop init.svc.$PROV), kamera terbaca: $n"
ls -lZ "$P" >> "$F" 2>&1
case $n in
    ''|0) catat "Kamera BELUM hidup. Kirim berkas ini: Download/kamera-fix.txt" ;;
    *) catat "SELESAI. Buka kamera sekarang." ;;
esac
