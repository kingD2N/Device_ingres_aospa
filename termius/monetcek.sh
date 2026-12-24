#!/system/bin/sh
# monetcek: cek sisa overlay Iconify / ColorBlendr dan kenapa warna Setelan belum ikut palet
# Ingres Parts (25/12/2026).
# HANYA MEMBACA. Jalankan di MT Manager setelah su. Hasil: /sdcard/Download/monetcek.txt

OUT=/sdcard/Download/monetcek.txt
[ "$(id -u)" = 0 ] || { echo "Jalankan su dulu."; exit 1; }
POLA='iconify|colorblendr|drdisagree'
ALL=$(cmd overlay list --user 0 2>/dev/null | cat)

warna() {   # $1 = paket yang dimuat, $2 = sumber daya
    v=$(cmd overlay lookup --user 0 "$1" "$2" 2>&1 | cat | head -n 1 | cut -c1-80)
    echo "$2 = $v"
}
jejak() {   # berkas asal nilai (overlay mana yang menang)
    echo "## $2"
    cmd overlay lookup --user 0 --verbose "$1" "$2" 2>&1 | cat | cut -c1-220 | head -n 14
}

{
    echo "monetcek $(date) | $(getprop ro.build.display.id) | build $(getprop ro.build.date)"

    echo "=== 1. aplikasi dan modul"
    pm list packages -u 2>/dev/null | cat | grep -iE "$POLA" || echo "(tidak ada paket Iconify/ColorBlendr)"
    echo "- modul:"
    for d in /data/adb/modules/* /data/adb/modules_update/*; do
        [ -d "$d" ] || continue
        s=aktif; [ -f "$d/disable" ] && s=mati; [ -f "$d/remove" ] && s="akan dihapus"
        ov=$(find "$d" -path '*overlay*' -name '*.apk' 2>/dev/null | wc -l)
        echo "  ${d##*/} [$s] $(sed -n 's/^name=//p' "$d/module.prop" 2>/dev/null) | apk overlay: $ov"
    done

    echo "=== 2. overlay bernama Iconify/ColorBlendr ([x] = menyala)"
    echo "$ALL" | grep -iE "$POLA" || echo "(tidak ada)"

    echo "=== 3. semua overlay yang menyala, per target"
    echo "$ALL" | awk '/^\[x\]/ { if (h != "") { print h; h = "" } print "  " $0; next } /^[^\[ ]/ { h = $0 }'

    echo "=== 4. urutan overlay framework (paling bawah menang)"
    cmd overlay list --user 0 android 2>/dev/null | cat

    echo "=== 5. berkas sisa"
    for d in /data/adb /data/app /data/resource-cache /data/overlays /product/overlay /system/product/overlay /system/overlay /system_ext/overlay /vendor/overlay /odm/overlay /data/data /data/user_de/0 /sdcard /sdcard/Android/data; do
        [ -d "$d" ] && find "$d" -maxdepth 6 2>/dev/null | grep -iE "$POLA" | head -n 25
    done | sort -u | head -n 80
    echo "- overlay buatan (fabricated):"
    ls -l /data/resource-cache 2>/dev/null | grep -i frro
    echo "- setelan:"
    for n in secure system global; do settings list $n 2>/dev/null | cat | grep -iE "$POLA" | cut -c1-200; done

    echo "=== 6. warna framework"
    for n in system_accent1_100 system_accent1_100_dark system_accent1_200 system_accent1_200_dark system_accent1_600 system_accent2_700 \
        system_neutral1_50 system_neutral1_50_dark system_neutral1_600 system_neutral1_600_dark system_neutral1_900 \
        system_primary_dark system_on_surface_dark system_on_surface_variant_dark system_surface_dark system_surface_container_dark \
        materialColorPrimary materialColorOnSurface materialColorOnSurfaceVariant \
        accent_device_default accent_device_default_dark accent_primary_device_default background_device_default_dark \
        text_color_primary_device_default_dark text_color_secondary_device_default_dark foreground_device_default_dark \
        holo_blue_light holo_green_light; do
        warna android "android:color/$n"
    done
    echo "=== 7. warna Setelan"
    for n in homepage_blue_fg homepage_blue_bg homepage_network_background settingslib_text_color_primary settingslib_text_color_secondary \
        settingslib_materialColorOnSurface settingslib_materialColorPrimary accent_select_primary_text; do
        warna com.android.settings "com.android.settings:color/$n"
    done
    echo "=== 8. siapa yang menang"
    for n in materialColorOnSurface materialColorOnSurfaceVariant accent_device_default_dark text_color_primary_device_default_dark system_neutral1_600; do
        jejak android "android:color/$n"
    done
    for n in drawable/ic_settings_wireless_filled drawable/ic_settings_display_filled layout/homepage_preference color/homepage_blue_fg style/TextAppearance_HomepageCardTitle; do
        jejak com.android.settings "com.android.settings:$n"
    done

    echo "=== 9. setelan tema"
    echo "tema: $(settings get secure theme_customization_overlay_packages 2>/dev/null | cat)"
    echo "gelap: $(cmd uimode night 2>/dev/null | cat)"
    echo "beranda compose: $(settings get system compose_homepage_enabled 2>/dev/null | cat) / $(settings get secure compose_homepage_enabled 2>/dev/null | cat) / $(settings get global compose_homepage_enabled 2>/dev/null | cat)"
    settings list secure 2>/dev/null | cat | grep -iE "monet|theme|black" | cut -c1-300
    settings list system 2>/dev/null | cat | grep -iE "monet|homepage|settings_" | cut -c1-300
    grep -hE 'name="(monet|ui_color)' /data/user_de/0/org.ingres.parts/shared_prefs/parts.xml 2>/dev/null
    echo "=== 10. log Ingres Parts"
    logcat -d -s IngresParts 2>/dev/null | cat | grep -iE "palet|overlay|monet" | tail -n 20 | cut -c1-300
    logcat -d 2>/dev/null | cat | grep -iE "OverlayManager|idmap" | grep -iE " [EW] |fail|denied|error" | tail -n 15 | cut -c1-300
    echo "SELESAI"
} > "$OUT" 2>&1

# Ringkasan di layar
nyala=$(echo "$ALL" | grep -iE "$POLA" | grep -c '^\[x\]')
ada=$(echo "$ALL" | grep -icE "$POLA")
modul=$(ls /data/adb/modules /data/adb/modules_update 2>/dev/null | grep -icE "$POLA")
apk=$(pm list packages -u 2>/dev/null | cat | grep -icE "com\.drdisagree")
echo "Aplikasi Iconify/ColorBlendr : $apk"
echo "Modul sisa                   : $modul"
echo "Overlay sisa terdaftar       : $ada (menyala: $nyala)"
if [ "$apk$modul$ada" = 000 ]; then echo "=> BERSIH dari Iconify/ColorBlendr"; else echo "=> MASIH ADA SISA"; fi
echo "Kirim Download/monetcek.txt"
