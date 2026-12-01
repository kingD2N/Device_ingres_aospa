#!/usr/bin/env python3
"""Konversi binding ADC 5.10 -> 6.6 (pola dari cape-pmic-overlay.dtsi LineageOS 6.6).

- blok &*_adc_tm: hapus io-channels induk; tiap kanal: reg = <indeks>,
  io-channels = <&vadc MACRO> pindah ke kanal, qcom,hw-settle-time -> qcom,hw-settle-time-us
- thermal-sensors = <&X_adc_tm MACRO> -> <&X_adc_tm indeks>
- macro PM8350_ADC7_* (function-like di 6.6) diberi SID (1)
Hanya file yang berbeda dari versi qcom 6.6 aslinya yang disentuh.
"""
import os
import re
import sys

ROOT = "/home/claude/k66/dt66/qcom"
ORIG = "/home/claude/k66/qdt/qcom"
SID_RE = re.compile(r"\b(PM8350_ADC7_[A-Z0-9_]+)\b(?!\s*\()")


def block_span(text, start):
    i = text.index("{", start)
    d = 0
    for k in range(i, len(text)):
        if text[k] == "{":
            d += 1
        elif text[k] == "}":
            d -= 1
            if d == 0:
                return i, k
    raise ValueError("kurung tidak seimbang")


def convert_adc_tm(text, log):
    maps = {}
    pos = 0
    while True:
        m = re.search(r"&([A-Za-z0-9_]+_adc_tm)\s*\{", text[pos:])
        if not m:
            break
        label = m.group(1)
        s = pos + m.start()
        ob, cb = block_span(text, s)
        body = text[ob + 1:cb]
        pio = re.search(r"\n[ \t]*io-channels\s*=\s*(<[^;]*);", body, re.S)
        vadc = "&pmk8350_vadc"
        if pio:
            vm = re.search(r"<\s*(&[A-Za-z0-9_]+)", pio.group(1))
            if vm:
                vadc = vm.group(1)
            body = body[:pio.start()] + body[pio.end():]
        idx = 0
        out = []
        p = 0
        mp = maps.setdefault(label, {})
        for cm in re.finditer(r"\n([ \t]*)([A-Za-z0-9_,@-]+)\s*\{", body):
            if cm.start() < p:
                continue
            cs, ce = block_span(body, cm.start())
            child = body[cs:ce]
            rm = re.search(r"reg\s*=\s*<\s*([A-Z0-9_]+(?:\(\d+\))?)\s*>\s*;", child)
            if rm and not rm.group(1).isdigit():
                ind = cm.group(1) + "\t"
                macro = rm.group(1)
                mp[re.sub(r"\(\d+\)$", "", macro)] = idx
                child = child[:rm.start()] + f"reg = <{idx}>;\n{ind}io-channels = <{vadc} {macro}>;" + child[rm.end():]
                child = re.sub(r"qcom,hw-settle-time\s*=", "qcom,hw-settle-time-us =", child)
                idx += 1
            out.append(body[p:cs] + child)
            p = ce
        out.append(body[p:])
        nb = "".join(out)
        text = text[:ob + 1] + nb + text[cb:]
        log.append(f"  {label}: {idx} kanal dikonversi" + (" (io-channels induk dihapus)" if pio else ""))
        pos = ob + 1 + len(nb)
    return text, maps


def main():
    allmaps = {}
    changed = []
    files = []
    for d, _, fs in os.walk(ROOT):
        for f in fs:
            if f.endswith((".dts", ".dtsi")):
                p = os.path.join(d, f)
                rel = os.path.relpath(p, ROOT)
                o = os.path.join(ORIG, rel)
                if os.path.isfile(o) and open(o, "rb").read() == open(p, "rb").read():
                    continue
                files.append(p)
    texts = {p: open(p, errors="ignore").read() for p in files}
    for p in files:
        log = []
        t, maps = convert_adc_tm(texts[p], log)
        for k, v in maps.items():
            allmaps.setdefault(k, {}).update(v)
        if log:
            changed.append(os.path.relpath(p, ROOT) + "\n" + "\n".join(log))
        texts[p] = t
    for p in files:
        t = texts[p]
        for label, mp in allmaps.items():
            def rep(m):
                mac = re.sub(r"\(\d+\)$", "", m.group(2))
                return f"<&{label} {mp[mac]}>" if mac in mp else m.group(0)
            t = re.sub(r"<&(" + re.escape(label) + r")\s+([A-Z0-9_]+(?:\(\d+\))?)\s*>", rep, t)
        t2 = SID_RE.sub(r"\1(1)", t)
        if t2 != open(p, errors="ignore").read():
            open(p, "w").write(t2)
            if not any(c.startswith(os.path.relpath(p, ROOT)) for c in changed):
                changed.append(os.path.relpath(p, ROOT) + "\n  (macro SID / thermal-sensors)")
    print("\n".join(changed))
    print("peta adc_tm:", {k: len(v) for k, v in allmaps.items()})


if __name__ == "__main__":
    main()
