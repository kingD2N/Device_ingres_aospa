#!/system/bin/sh
# Cek kenapa HAL layar (SDM) EvoX kernel 6.6 merakit semua lapisan lewat GPU.
# SDM hanya memakai hardware layar kalau libsdmextension.so berhasil dimuat;
# kalau gagal, semua lapisan jatuh ke GPU. Jalankan segera setelah reboot.
# Dijalankan di HP sebagai root:
#   su -c "sh /sdcard/Download/sdm66.sh"
# Hasil: /sdcard/Download/sdm66.txt

O=/sdcard/Download/sdm66.txt
P=$(pidof vendor.qti.hardware.display.composer-service)

{
echo "== composer pid=$P uptime=$(cut -d' ' -f1 /proc/uptime) detik"
echo "== library layar yang termuat di composer"
grep -oE "/[^ ]*\.so" /proc/$P/maps 2>/dev/null | sort -u \
    | grep -iE "sdm|display|drm|qdMeta|gralloc|snap|qservice|qos|sku|tinyxml|memutils|intervm|vmfile|qrtr|thermal|hidltransport|crypto|ssl|testutils"
echo "== dependensi libsdmextension.so"
for n in libsdmextension.so libdisplaydebug.so libsdmutils.so libdisplayqos.so \
        libsdm-color.so libdisplayskuutils.so libtinyxml2_1.so libtestutils.so \
        libcrypto.so libssl.so libsdmdal.so libsdedrm.so libmemutils.so \
        libvmfilexfer.so libintervmipc.so libdrm.so libhidltransport.so \
        android.hardware.thermal@1.0.so android.hardware.thermal@2.0.so libqrtr.so; do
    if [ -e /vendor/lib64/$n ]; then echo "ada    /vendor/lib64/$n"
    elif [ -e /system/lib64/$n ]; then echo "SYSTEM /system/lib64/$n"
    else echo "HILANG $n"; fi
done
echo "== log SDM sejak boot"
logcat -b all -d 2>/dev/null \
    | grep -E " SDM |SDM  *:|CoreImpl|Strategy|sdmextension|ExtensionInterface|ResourceImpl|HWInfoDRM" \
    | grep -v "GetSupportedBitClkRate\|previously loaded IMapper" | head -200
echo "== log linker terkait layar"
logcat -b all -d 2>/dev/null | grep -iE "dlopen|CANNOT LINK|not found" \
    | grep -iE "sdm|display|composer|qti" | head -40
echo "== baris log tertua yang masih tersimpan"
logcat -b all -d 2>/dev/null | head -2
} > "$O" 2>&1

echo "selesai: $O"
