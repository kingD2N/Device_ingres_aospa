#!/usr/bin/env python3
"""Gabungkan overlay ingres (papan + audio + layar + kamera) jadi satu dtbo.

Di 5.10 dtbo techpack digabung oleh merge_dtbs; di 6.6 (kleaf) dtbo.img hanya berisi
overlay dari platform_map, dan bootloader menerapkan satu dtbo. Isi tiap .dts techpack
dipindah ke .dtsi (tanpa header /dts-v1/ /plugin/ dan blok root), lalu di-include
oleh satu overlay ingres-sm8450-overlay.dts.
"""
import re

Q = "/home/claude/k66/dt66/qcom"
PARTS = {
    "audio/ingres-audio-mtp.dts": "audio/ingres-audio-mtp-body.dtsi",
    "display/display/ingres-sde-display-mtp-overlay.dts": "display/display/ingres-sde-display-mtp-body.dtsi",
    "camera/ingres-sm8450-camera-sensor.dts": "camera/ingres-sm8450-camera-sensor-body.dtsi",
}


def strip_root(text):
    text = re.sub(r"^\s*/dts-v1/;\s*$", "", text, flags=re.M)
    text = re.sub(r"^\s*/plugin/;\s*$", "", text, flags=re.M)
    m = re.search(r"(^|\n)\s*/\s*\{", text)
    if m:
        i = text.index("{", m.start())
        d = 0
        for k in range(i, len(text)):
            if text[k] == "{":
                d += 1
            elif text[k] == "}":
                d -= 1
                if d == 0:
                    end = text.index(";", k) + 1
                    text = text[:m.start()] + "\n" + text[end:]
                    break
    return text


for src, dst in PARTS.items():
    body = strip_root(open(f"{Q}/{src}").read())
    open(f"{Q}/{dst}", "w").write(
        f"/* Isi {src.split('/')[-1]} tanpa header & blok root; dipakai ingres-sm8450-overlay.dts (6.6). */\n" + body)

board = open(f"{Q}/ingres-sm8450-pm8008-overlay.dts").read()
root = re.search(r"/\s*\{.*?\n\};", board, re.S).group(0)
out = f"""/dts-v1/;
/plugin/;

/*
 * POCO F4 GT / Redmi K50G (ingres) - overlay tunggal untuk kernel 6.6 (kleaf).
 * = ingres-sm8450-pm8008-overlay + audio + layar + kamera (dulu digabung merge_dtbs).
 */

#include "ingres-sm8450.dtsi"
#include "ingres-wl2866d.dtsi"
#include "audio/ingres-audio-mtp-body.dtsi"
#include "display/display/ingres-sde-display-mtp-body.dtsi"
#include "camera/ingres-sm8450-camera-sensor-body.dtsi"

{root}
"""
open(f"{Q}/ingres-sm8450-overlay.dts", "w").write(out)
print("ingres-sm8450-overlay.dts dibuat")
