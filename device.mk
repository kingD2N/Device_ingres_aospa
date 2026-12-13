#
# Copyright (C) 2021 The Android Open Source Project
#           (C) 2022-2025 Paranoid Android
#
# SPDX-License-Identifier: Apache-2.0
#

# /data tanpa enkripsi (decrypt). Wajib format data saat pertama kali flash.
# Build terenkripsi: DECRYPT=0 bash <script build>
TARGET_DECRYPTED_DATA ?= true

# Dolby UI: LunarisDolby (dari paket tambahan), bukan XiaomiDolby
TARGET_USES_LUNARIS_DOLBY := true

# Ingres Parts (baterai, thermal, mode game, layar & sentuhan, speaker), sama dengan ROM lain.
# Diset sebelum sm8450-common dan paket tambahan. Profil thermal dan sentuhan 480 Hz diatur
# Ingres Parts: sakelar polling sentuh AOSPA disembunyikan (IngresPartsSettingsOverlay), dan
# XiaomiParts tidak menjalankan layanan thermal/polling sentuhnya bila Ingres Parts terpasang.
INGRES_ADDONS_PARTS := true

# Inherit from sm8450-common
$(call inherit-product, device/xiaomi/sm8450-common/common.mk)

# Audio
$(call soong_config_set_bool,android_hardware_audio,skip_speaker_layout_channel_mask_field,true)

# Characteristics
PRODUCT_CHARACTERISTICS := nosdcard

# Kernel (prebuilt: device/xiaomi/ingres-kernel)
KERNEL_PREBUILT_DIR := $(LOCAL_PATH)-kernel

# Source kernel LineageOS 24 (kernel/xiaomi/*) hanya dipakai build-los-kernel.sh
# untuk mengisi KERNEL_PREBUILT_DIR; Android.mk/bp di dalamnya jangan ikut dibaca.
PRODUCT_SOURCE_ROOT_DIRS += -kernel/xiaomi

# Kernel prebuilt (MIX kernel) sengaja memakai CONFIG_SYSVIPC=y dan
# CONFIG_IP6_NF_NAT=y, sedangkan matriks VINTF Android 17 terbaru (FCM 6 /
# kernel 5.10) mewajibkan keduanya =n -> paket OTA gagal dibuat
# ("Runtime info and framework compatibility matrix are incompatible").
# Lewati pemeriksaan konfigurasi kernel saat membuat OTA; UFFD GC diisi
# manual karena versi kernel tidak lagi dibaca otomatis (GKI 5.10 mendukung).
PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false
PRODUCT_ENABLE_UFFD_GC := true

# Keylayout
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/keylayout/uinput-fpc.kl:$(TARGET_COPY_OUT_VENDOR)/usr/keylayout/uinput-fpc.kl \
    $(LOCAL_PATH)/configs/keylayout/uinput-goodix.kl:$(TARGET_COPY_OUT_VENDOR)/usr/keylayout/uinput-goodix.kl

# Namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)

# Overlays
ifeq ($(INGRES_ADDONS_PARTS),true)
PRODUCT_PACKAGES += \
    IngresPartsSettingsOverlay
endif
PRODUCT_PACKAGES += \
    AOSPAIngresFrameworksOverlay \
    IngresApertureOverlay \
    IngresFrameworksOverlay \
    IngresNfcOverlay \
    IngresSettingsProviderOverlay \
    IngresSystemUIOverlay \
    IngresWifiOverlay

# SELinux Treble Labeling (Android 17): label app GameKeys/MIUI Camera/Dolby dari
# paket tambahan ada di sepolicy vendor; laporkan sebagai peringatan saja
PRODUCT_ENFORCE_SELINUX_TREBLE_LABELING := false

# Shipping API
PRODUCT_SHIPPING_API_LEVEL := 31

# Paket tambahan: GameKeys, LED, Dolby Lunaris, JamesDSP, MIUI Camera
# (vendor/ingres/addons, lihat local manifest)
INGRES_ADDONS_ROM := aospa
$(call inherit-product-if-exists, vendor/ingres/addons/addons.mk)

# Vendor blobs
$(call inherit-product, vendor/xiaomi/ingres/ingres-vendor.mk)

# Gboard ingres (fix_gboard di skrip build): Play Store tidak bisa update Gboard mod diam-diam.
# Penanda hanya dibuat saat Gboard ingres terpasang; GBOARD_STOCK=1 = Gboard GApps biasa.
ifneq ($(wildcard vendor/gms/.ingres-gboard-mod vendor/pixel/gms/.ingres-gboard-mod vendor/google/gms/.ingres-gboard-mod),)
PRODUCT_COPY_FILES += \
    device/xiaomi/ingres/configs/sysconfig/ingres-gboard-update-owner.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/sysconfig/ingres-gboard-update-owner.xml
endif
