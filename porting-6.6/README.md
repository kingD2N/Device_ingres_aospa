# Porting kernel 6.6 untuk ingres (POCO F4 GT / Redmi K50G)

Alat untuk memporting devicetree ingres dari kernel 5.10 ke kernel 6.6 (basis LineageOS
`lineage-23.2-6.6`). Hasilnya ada di branch `lineage-24.0-6.6` repo
`kingD2N/android_kernel_xiaomi_sm8450-devicetrees`.

## Status (Desember 2026)

| Bagian | Status |
|---|---|
| Devicetree waipio (SM8450) + overlay ingres | selesai, compile & overlay terverifikasi |
| Kernel 6.6 (`kingD2N/android_kernel6_xiaomi_sm8450`, 6.6.144) | sudah ada (port waipio dari dev LineageOS + driver ingres dari neo vortex) |
| Modul vendor 6.6 (kamera, layar, audio) | belum: patch Xiaomi 5.10 harus dipindah (kamera ±11.350 baris, layar ±2.490, audio ±920) |
| Repo build kleaf (`-build`) | belum |
| Device tree ROM (BoardConfig 6.6, daftar modul, system_dlkm) | belum (acuan: perubahan OSOM ingot di Gerrit LineageOS) |
| Blob HAL yang cocok dengan 6.6 (audio, smcinvoke, lokasi, mungkin kamera/layar) | belum |
| Build EvoX percobaan (`KERNEL_66=1`) | belum |

## Cara kerja alat

Merge 3 arah **per node/properti** (bukan per baris):

- basis  = file qcom 5.10 (`LineageOS/android_kernel_qcom_sm8450-devicetrees`, `lineage-20`)
- sisi 1 = file qcom 6.6 (branch `lineage-23.2-6.6`) - perubahan LineageOS untuk 6.6
- sisi 2 = file Xiaomi 5.10 kita (`kingD2N/android_kernel_xiaomi_sm8450-devicetrees`, `lineage-24.0`)

File waipio yang belum ada di 6.6 memakai pasangan cape-nya sebagai pola perubahan 6.6.
Rename node (mis. `&apps_rsc` -> `&apps_rsc_drv2`) dikenali bila alamat unit sama.

| File | Fungsi |
|---|---|
| `dtsmerge.py` | merge 3 arah DTS per node; catatan cek manual ke `merge.log` |
| `port_dt.py` | telusuri `#include` dari dts ingres/waipio, porting semua file |
| `adc66.py` | binding ADC 6.6: SID macro PM8350, adc_tm per kanal, thermal-sensors indeks |
| `fixes/10_ingres_combined.py` | satu overlay `ingres-sm8450-overlay.dts` (papan + audio + layar + kamera) |
| `fixes/20_pcie_clocknames.py` | clock-names PCIe waipio (pcie1 = 16 clock) |
| `fixes/30_bootargs_targets.py` | bootargs, target Makefile & `platform_map.bzl` |
| `pipeline.sh` | jalankan semua langkah dari nol |
| `dtbuild.sh` | compile cpp + dtc seperti build kernel |
| `verify.sh` | compile semua target, terapkan overlay ke 4 base, cek konsistensi |
| `checkcells.py` | cek jumlah clocks/resets/interconnects/power-domains/io-channels vs `-names` |

Path di skrip mengarah ke `/home/claude/k66` (clone: `qdt510`, `qdt`, `xdt`, `kernel`, `qmods`).

## Temuan penting

- Devicetree 6.6 LineageOS hanya punya cape (SM8475); target kleaf `waipio` di sana membangun dtb cape.
- Di 6.6 (kleaf) `dtbo.img` hanya berisi overlay dari `platform_map.bzl`; overlay techpack
  tidak lagi digabung `merge_dtbs`, jadi ingres memakai satu overlay gabungan.
- Fastrpc pindah ke driver baru (`dsp/<target>/*-dsp.dtsi`); waipio = cape kecuali mask SMMU CDSP `0x1420`.
- Macro ADC7 PM8350 di 6.6 butuh SID: `PM8350_ADC7_AMUX_THM1_100K_PU(1)`.
- LineageOS 24 membangun kernel 6.6 lewat kleaf: dependency `{"type": "kernel", "version": "6.6"}`
  + `TARGET_KERNEL_PLATFORM_TARGET` + repo `-kernel`, `-build`, `-devicetrees`, `-modules`
  di `kernel/platform/kernel-6.6/vendor/<oem>/<device>-*`.
