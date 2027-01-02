#!/system/bin/sh
# Memulihkan kamera yang hitam karena ada berkas kamera yang isinya rusak (data sensor, tuning, pustaka).
#
# Semua berkas kamera di HP dicocokkan dengan sidik jari aslinya (kamera-daftar.txt). Yang beda diperiksa dulu:
#   - rusak hanya di memori (cache): dibaca ulang dari penyimpanan, selesai
#   - rusak di penyimpanan: berkas asli diambil dari repo vendor, dicocokkan, lalu dipasang DI ATAS yang rusak.
#     Partisi vendor tidak ditulis. Diulang sendiri tiap HP menyala, dan berhenti sendiri begitu ROM yang
#     terpasang sudah berisi berkas yang benar.
#
# Jalankan di terminal MT Manager setelah `su`:
#   sh kamera-fix.sh          periksa dan pulihkan
#   sh kamera-fix.sh lepas    kembalikan seperti semula
# Hasil: Download/kamera-fix.txt
U=https://raw.githubusercontent.com/kingD2N
ASLI=$U/proprietary_vendor_xiaomi_ingres/lineage-24.0-a17/proprietary
DAFTAR=$U/Device_ingres_aospa/main/termius/kamera-daftar.txt
D=/data/adb/ingres-kamera
B=/data/adb/post-fs-data.d/ingres-kamera.sh
F=/sdcard/Download/kamera-fix.txt
L=$D/pasang.txt                 # "<sidik> <berkas di HP>", dibaca skrip boot
BB=/data/adb/ksu/bin/busybox
PROV=vendor.camera-provider-2-7

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi
# Sidik jari seperti milik git (blob), sama dengan isi kamera-daftar.txt
sidik() { [ -f "$1" ] && { printf 'blob %s\0' "$(stat -c %s "$1")"; cat "$1"; } | sha1sum | cut -d' ' -f1; }
catat() { echo "$*"; echo "$*" >> "$F"; }
ambil() { curl -fsSL "$1" -o "$2" 2>/dev/null || $BB wget -qO "$2" "$1" 2>/dev/null; }
# Dijalankan di ruang mount milik init, supaya layanan kamera ikut melihatnya.
global() { nsenter -t 1 -m sh "$@"; }
henti() { am force-stop com.android.camera >/dev/null 2>&1; setprop ctl.stop "$PROV"; setprop ctl.stop cameraserver; sleep 2; }
mulai() { setprop ctl.start "$PROV"; sleep 3; setprop ctl.start cameraserver; sleep 6; }
buang_cache() { sync; echo 3 > /proc/sys/vm/drop_caches; sleep 1; echo 3 > /proc/sys/vm/drop_caches; }
jumlah() { timeout 12 dumpsys media.camera </dev/null 2>/dev/null | cat | sed -n 's/^Number of camera devices: *//p' | head -n 1; }
akhir() {
    catat "Sensor: $(getprop persist.vendor.camera.mi.module.info) $(getprop persist.vendor.camera.mi.module.infoext)"
    catat "Kamera terbaca: $(jumlah)"
}
# Pola kerusakan: di mana, seberapa banyak, dan isinya jadi apa. Untuk mencari asal kerusakannya.
pola() {   # $1 = yang rusak, $2 = yang asli
    cmp -l "$1" "$2" > "$D/beda.txt" 2>/dev/null
    echo "byte berbeda: $(wc -l < "$D/beda.txt")"
    echo "per halaman 4 KB (nomor halaman, jumlah byte):"
    awk '{p = int(($1 - 1) / 4096); if (!(p in n)) u[++m] = p; n[p]++} END {for (i = 1; i <= m && i <= 40; i++) print "  " u[i], n[u[i]]; if (m > 40) print "  ... total " m " halaman"}' "$D/beda.txt"
    echo "posisi, rusak, asli (oktal):"; head -n 24 "$D/beda.txt"; echo ...; tail -n 4 "$D/beda.txt"
    o=$(head -n 1 "$D/beda.txt" | awk '{print int(($1 - 1) / 16) * 16}')
    if [ -n "$o" ]; then
        echo "rusak:"; dd if="$1" bs=16 skip=$((o / 16)) count=8 2>/dev/null | xxd
        echo "asli:";  dd if="$2" bs=16 skip=$((o / 16)) count=8 2>/dev/null | xxd
    fi
    rm -f "$D/beda.txt"
}

mkdir -p "$D" /data/adb/post-fs-data.d /sdcard/Download
: > "$F"
catat "ROM: $(getprop ro.mixos.version) $(getprop ro.build.date), nyala $(cut -d. -f1 /proc/uptime) detik"
{ cat /proc/version; grep ' /vendor ' /proc/mounts; } >> "$F" 2>&1

# Pasangan dari perbaikan sebelumnya dilepas dulu, supaya yang diperiksa berkas ROM yang sebenarnya
{
    echo "[ -f $L ] && while read -r s p; do umount \"\$p\" 2>/dev/null; done < $L"
    echo "umount /vendor/lib64/camera/com.qti.sensormodule.ingres_sunny_imx596_front.bin 2>/dev/null"
    echo "true"
} > "$D/lepas.sh"
if [ "$1" = lepas ]; then
    henti; global "$D/lepas.sh"; rm -f "$B" "$L"; mulai
    catat "Sudah dilepas."; akhir; exit 0
fi

echo "1/3  Memeriksa berkas kamera..."
if ! ambil "$DAFTAR" "$D/daftar.txt" || [ "$(wc -l < "$D/daftar.txt")" -lt 800 ]; then
    catat "Daftar berkas gagal diunduh. Periksa internet, lalu ulangi. Tidak ada yang diubah."; exit 1
fi
henti
global "$D/lepas.sh"
: > "$D/rusak.txt"
while read -r h p; do
    [ -f "$p" ] && [ "$(sidik "$p")" != "$h" ] && echo "$h $p" >> "$D/rusak.txt"
done < "$D/daftar.txt"
n=$(wc -l < "$D/rusak.txt")
if [ "$n" = 0 ]; then
    rm -f "$B" "$L"; mulai
    catat "Semua berkas kamera benar."; akhir; exit 0
fi
catat "Berkas yang isinya beda: $n"
if [ "$n" -gt 20 ]; then
    mulai; catat "Terlalu banyak untuk sebuah kerusakan, kemungkinan ROM ini memakai berkas versi lain. Tidak ada yang diubah."
    head -n 30 "$D/rusak.txt" >> "$F"; exit 1
fi

echo "2/3  Membaca ulang dari penyimpanan dan mengambil berkas asli..."
i=0
while read -r h p; do
    i=$((i + 1)); cp "$p" "$D/rusak-$i"
done < "$D/rusak.txt"
buang_cache
: > "$L.baru"; i=0; gagal=0; memori=0
while read -r h p; do
    i=$((i + 1)); nama=$(basename "$p")
    catat "- $p"
    s1=$(sidik "$D/rusak-$i"); s2=$(sidik "$p")
    # Langsung dari penyimpanan, tanpa lewat cache
    $BB dd if="$p" of="$D/langsung" bs=1M iflag=direct 2>/dev/null; s3=$(sidik "$D/langsung"); rm -f "$D/langsung"
    echo "  sidik: asli $h, di cache $s1, dibaca ulang $s2, langsung ${s3:-tidak bisa}" >> "$F"
    if ! ambil "$ASLI$p" "$D/$nama" </dev/null || [ "$(sidik "$D/$nama")" != "$h" ]; then
        rm -f "$D/$nama" "$D/rusak-$i"; gagal=1
        if [ "$s2" = "$h" ]; then catat "  rusak hanya di memori, di penyimpanan benar"; memori=1; gagal=0
        else catat "  berkas asli gagal diunduh atau tidak utuh, dilewati"; fi
        continue
    fi
    pola "$D/rusak-$i" "$D/$nama" >> "$F" 2>&1
    rm -f "$D/rusak-$i"
    if [ "$s2" = "$h" ]; then
        catat "  rusak hanya di memori, di penyimpanan benar"; memori=1; rm -f "$D/$nama"; continue
    fi
    catat "  rusak di penyimpanan, berkas asli dipasang di atasnya"
    k=$(stat -c %C "$p" 2>/dev/null); chown 0:0 "$D/$nama"; chmod 644 "$D/$nama"; chcon "${k:-u:object_r:vendor_file:s0}" "$D/$nama"
    echo "$h $p" >> "$L.baru"
done < "$D/rusak.txt"
mv "$L.baru" "$L"

if [ -s "$L" ]; then
    cat > "$B" <<X
#!/system/bin/sh
# Dibuat kamera-fix.sh (kingD2N). Aman dihapus kalau ROM-nya sudah diganti.
s() { [ -f "\$1" ] && { printf 'blob %s\\0' "\$(stat -c %s "\$1")"; cat "\$1"; } | sha1sum | cut -d' ' -f1; }
while read -r h p; do
    a=$D/\$(basename "\$p")
    [ -f "\$p" ] && [ "\$(s "\$p")" != "\$h" ] && [ "\$(s "\$a")" = "\$h" ] && mount --bind "\$a" "\$p"
done < $L
true
X
    chmod 755 "$B"; global "$B"
    while read -r h p; do
        printf '. /dev/null; cat "%s"\n' "$p" > "$D/cek.sh"
        x=$({ printf 'blob %s\0' "$(stat -c %s "$D/$(basename "$p")")"; global "$D/cek.sh" </dev/null; } | sha1sum | cut -d' ' -f1)
        [ "$x" = "$h" ] || { catat "Belum terpasang: $p"; gagal=1; }
    done < "$L"
    rm -f "$D/cek.sh"
else
    rm -f "$B" "$L"
fi

echo "3/3  Layanan kamera dimulai ulang..."
mulai
akhir
case "$(getprop persist.vendor.camera.mi.module.info)" in
    *back_main=none*|'') gagal=1 ;;
esac
if [ "$gagal" = 0 ]; then catat "SELESAI. Buka kamera sekarang, lalu kirim Download/kamera-fix.txt"
else catat "Kamera utama BELUM kembali. Kirim berkas ini: Download/kamera-fix.txt"; fi
