#!/system/bin/sh
# Cek NFC: apakah chip mendeteksi kartu dan alat pembaca. Hanya membaca: tidak mengubah setelan.
# Isi kartu (nomor, saldo) dan nama aplikasi TIDAK dicatat, hanya jenis kejadiannya.
#
# Jalankan di terminal MT Manager setelah `su`, NFC menyala, layar tetap menyala.
# Siapkan satu kartu nirsentuh: e-money/Flazz/TapCash, kartu ATM berlogo gelombang, atau e-KTP.
# Hasil: Download/nfc-cek.txt
F=/sdcard/Download/nfc-cek.txt
T=/data/local/tmp/nfc-cek.tmp

if [ "$(id -u)" != 0 ]; then echo "Jalankan su dulu, lalu ulangi."; exit 1; fi

# Rekam $1 detik, lalu simpan hanya 4 angka awal tiap pesan chip (jenis kejadian, tanpa isi).
rekam() {
    mulai=$(date '+%m-%d %H:%M:%S.000')
    sleep "$1"
    logcat -d -v time -b main,system -T "$mulai" 2>/dev/null \
        | grep -aE 'NxpNciR|NfcDispatcher|NfcService: .*(Tag|tag)|libnfc_nci.*(ACTIVATED|SELECT_RESULT|DISC_RESULT)' \
        | sed -E 's/(NxpNciR[^>]*> [0-9A-F]{4})[0-9A-F]*/\1/; s/(ID|id|uid|UID|Uid)[:=] *\[?[0-9A-Fa-f ,x-]+\]?/\1=(disembunyikan)/g' \
        | sed -E 's/(NfcDispatcher|NfcService)([^:]*): .*/\1\2: (ada kejadian)/' > "$T"
}
ada() { grep -aqE "> ($1)" "$T"; }

mkdir -p /sdcard/Download
{
    echo "######## ROM"
    getprop ro.build.display.id; getprop ro.build.version.incremental; getprop ro.build.version.release
    getprop ro.product.device; uname -r
    echo; echo "######## NFC"
    dumpsys nfc 2>/dev/null | cat | grep -iE '^ *(mState|state|mScreenState|mIsSecureNfcEnabled|mIsReaderOptionEnabled|mIsAlwaysOnEnabled|mTechMask|mEnableLPD|mEnableReader|mEnableHostRouting)' | head -n 20
    echo "setelan nfc_on=$(settings get global nfc_on 2>&1 | cat)"
    ls -l /dev/nq-nci /vendor/libnfc-nxp_RF.conf 2>&1
    md5sum /vendor/etc/libnfc-nxp.conf /vendor/libnfc-nxp_RF.conf 2>&1
} > "$F" 2>&1

echo "Lepas casing yang tebal atau bercincin logam. Layar jangan mati."
echo
echo "1/2  Tempel KARTU ke bagian belakang HP, mulai dari dekat kamera."
echo "     Geser pelan ke bawah. Waktu 20 detik, mulai sekarang..."
rekam 20
if ada '6105|6103'; then K="TERDETEKSI"; else K="TIDAK TERDETEKSI"; fi
echo "     Kartu: $K"
{ echo; echo "######## UJI 1 KARTU: $K"; cat "$T"; } >> "$F" 2>&1

echo
echo "2/2  Jauhkan kartu. Tempel punggung HP LAIN yang NFC-nya menyala (atau mesin EDC)."
echo "     Kalau tidak ada, biarkan saja. Waktu 15 detik, mulai sekarang..."
rekam 15
if ada '6107|6105|6103'; then P="TERDETEKSI"; else P="TIDAK TERDETEKSI"; fi
echo "     HP lain / pembaca: $P"
{ echo; echo "######## UJI 2 HP LAIN / PEMBACA: $P"; cat "$T"; } >> "$F" 2>&1

{
    echo; echo "######## GALAT"
    logcat -d -b main,system,crash 2>/dev/null \
        | grep -aE 'FATAL EXCEPTION.*nfc|Process: com\.android\.nfc|nfc-service\.nxp.*(abort|died|Fatal)|NxpHal.*(recover|FAILED)|avc: *denied.*tcontext=[^ ]*nfc' | tail -n 40
    dmesg 2>/dev/null | grep -iE 'nq-nci|nfc|sn1x' | tail -n 40
    echo; echo "######## AKHIR"
} >> "$F" 2>&1
: > "$T"
echo; echo "SELESAI. Kirim berkas ini: Download/nfc-cek.txt"
