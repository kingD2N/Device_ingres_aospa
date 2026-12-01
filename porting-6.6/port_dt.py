#!/usr/bin/env python3
"""Porting devicetree waipio + ingres dari 5.10 (Xiaomi) ke basis qcom 6.6.

Hasil ditulis ke OUT (salinan qdt 6.6 + file hasil porting).
Laporan per file ke port-report.txt, catatan merge ke merge.log.
"""
import os
import re
import shutil
import subprocess
import sys

K = "/home/claude/k66"
Q5 = f"{K}/qdt510/qcom"   # qcom 5.10 (basis)
Q6 = f"{K}/qdt/qcom"      # qcom 6.6 (LineageOS)
X = f"{K}/xdt/qcom"       # Xiaomi 5.10 (kita)
OUT = f"{K}/dt66/qcom"
PORT = f"{K}/port"

ROOTS = [
    "waipio.dts", "waipio-v2.dts", "waipiop.dts", "waipiop-v2.dts",
    "ingres-sm8450-pm8008-overlay.dts",
    "audio/ingres-audio-mtp.dts",
    "display/display/ingres-sde-display-mtp-overlay.dts",
    "camera/ingres-sm8450-camera-sensor.dts",
]

# include techpack khusus cape di basis 6.6 -> padanan waipio
INCLUDE_FIX = {
    "camera/cape-camera.dtsi": "camera/waipio-camera.dtsi",
    "display/display/cape-sde.dtsi": "display/display/waipio-sde.dtsi",
    "dsp/cape/cape-dsp.dtsi": "dsp/waipio/waipio-dsp.dtsi",
    "mmrm/cape-mmrm.dtsi": "mmrm/waipio-mmrm.dtsi",
}

INC_RE = re.compile(r'^\s*#include\s+"([^"]+)"', re.M)

report = []


def exists(root, rel):
    return os.path.isfile(os.path.join(root, rel))


def same(a, b):
    return open(a, "rb").read() == open(b, "rb").read()


def merge(base, ours, theirs, out):
    r = subprocess.run([sys.executable, "-I", f"{PORT}/dtsmerge.py", base, ours, theirs, out,
                        f"{PORT}/merge.log"], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"merge gagal {theirs}: {r.stderr}")
    return r.stdout.strip().rsplit(":", 1)[-1].strip()


def cape_analog(rel):
    d, b = os.path.split(rel)
    if "waipio" not in b:
        return None
    return os.path.join(d, b.replace("waipio", "cape", 1))


TOP_DTS_FROM_XIAOMI = {"waipio.dts", "waipio-v2.dts", "waipiop.dts", "waipiop-v2.dts"}


def port_file(rel):
    out = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    inX, in5, in6 = exists(X, rel), exists(Q5, rel), exists(Q6, rel)
    if os.path.basename(rel).startswith("cape"):
        return "cape: dibiarkan versi 6.6 (tidak dipakai ingres)"
    if rel in TOP_DTS_FROM_XIAOMI:
        shutil.copy(f"{X}/{rel}", out)
        return "Xiaomi 5.10 (dts teratas, include tetap ke dtsi waipio)"
    if in6 and not inX:
        return "6.6 (tidak ada di 5.10 Xiaomi)"  # sudah ada di salinan 6.6
    if inX and in5 and in6:
        if same(f"{X}/{rel}", f"{Q5}/{rel}"):
            return "6.6 (Xiaomi tidak mengubah)"
        if same(f"{Q5}/{rel}", f"{Q6}/{rel}"):
            shutil.copy(f"{X}/{rel}", out)
            return "Xiaomi 5.10 (6.6 tidak mengubah)"
        note = merge(f"{Q5}/{rel}", f"{Q6}/{rel}", f"{X}/{rel}", out)
        return f"MERGE 3-arah nama sama ({note})"
    if inX and not in6:
        c = cape_analog(rel)
        if c and exists(Q5, c) and exists(Q6, c):
            if same(f"{Q5}/{c}", f"{Q6}/{c}"):
                shutil.copy(f"{X}/{rel}", out)
                return f"Xiaomi 5.10 ({c} tidak berubah di 6.6)"
            note = merge(f"{Q5}/{c}", f"{Q6}/{c}", f"{X}/{rel}", out)
            return f"MERGE 3-arah pola {c} ({note})"
        shutil.copy(f"{X}/{rel}", out)
        return "SALIN 5.10 (cek manual)" + (f" [pasangan {c} hilang di 6.6]" if c and exists(Q5, c) else "")
    if inX and in6 and not in5:
        if same(f"{X}/{rel}", f"{Q6}/{rel}"):
            return "6.6 (sama)"
        shutil.copy(f"{X}/{rel}", out)
        return "Xiaomi 5.10 (tidak ada di qcom 5.10, cek)"
    return "TIDAK DITEMUKAN"


def resolve(cur, name):
    for base in (os.path.dirname(cur), "", "audio", "camera", "display", "display/display"):
        rel = os.path.normpath(os.path.join(base, name))
        if exists(OUT, rel) or exists(X, rel) or exists(Q6, rel):
            return rel
    return None


def main():
    if os.path.isdir(f"{K}/dt66"):
        shutil.rmtree(f"{K}/dt66")
    shutil.copytree(f"{K}/qdt", f"{K}/dt66", ignore=shutil.ignore_patterns(".git"))
    if os.path.exists(f"{PORT}/merge.log"):
        os.remove(f"{PORT}/merge.log")
    todo, done, missing = list(ROOTS), set(), []
    while todo:
        rel = todo.pop(0)
        if rel in done:
            continue
        done.add(rel)
        how = port_file(rel)
        report.append(f"{rel:70s} {how}")
        path = os.path.join(OUT, rel)
        if not os.path.isfile(path):
            continue
        text = open(path, errors="ignore").read()
        for old, new in INCLUDE_FIX.items():
            if f'"{old}"' in text:
                text = text.replace(f'"{old}"', f'"{new}"')
                open(path, "w").write(text)
                report.append(f"    include {old} -> {new}")
        for inc in INC_RE.findall(text):
            r = resolve(rel, inc)
            if r is None:
                missing.append(f"{inc} (dari {rel})")
            elif r not in done:
                todo.append(r)
    with open(f"{PORT}/port-report.txt", "w") as f:
        f.write("\n".join(report) + "\n")
        f.write("\nINCLUDE HILANG:\n" + "\n".join(missing) + "\n")
    print(f"{len(done)} file diproses, {len(missing)} include hilang")


if __name__ == "__main__":
    main()
