#!/usr/bin/env python3
"""clock-names PCIe waipio untuk 6.6.

Waipio PCIe punya jumlah clock berbeda dari cape, jadi daftar clock-names cape 6.6 tidak
boleh dipakai mentah. Nama waipio 5.10 diganti satu per satu memakai peta rename
cape 5.10 -> cape 6.6 (urutan yang sama), lalu jumlahnya dicek terhadap 'clocks'.
"""
import re

K = "/home/claude/k66"
NODES = ["pcie@1c00000", "pcie@1c08000"]


def block(text, key):
    for pat in (key, "qcom," + key):
        i = text.find(pat + " {")
        if i >= 0:
            break
    else:
        return None, None, None
    d = 0
    j = text.index("{", i)
    for k in range(j, len(text)):
        if text[k] == "{":
            d += 1
        elif text[k] == "}":
            d -= 1
            if d == 0:
                return i, k, text[i:k]
    return None, None, None


def names(blk):
    m = re.search(r"\n(\s*)clock-names\s*=\s*(.*?);", blk, re.S)
    return re.findall(r'"([^"]+)"', m.group(2)) if m else None


def nclocks(blk):
    m = re.search(r"\n\s*clocks\s*=\s*(.*?);", blk, re.S)
    return len(re.findall(r"<", m.group(1))) if m else None


c5 = open(f"{K}/qdt510/qcom/cape-pcie.dtsi").read()
c6 = open(f"{K}/qdt/qcom/cape-pcie.dtsi").read()
w5 = open(f"{K}/xdt/qcom/waipio-pcie.dtsi").read()
outp = f"{K}/dt66/qcom/waipio-pcie.dtsi"
out = open(outp).read()

for node in NODES:
    n5 = names(block(c5, node)[2])
    n6 = names(block(c6, node)[2])
    mp = dict(zip(n5, n6)) if n5 and n6 and len(n5) == len(n6) else {}
    wn = names(block(w5, node)[2])
    new = []
    for nm in wn:
        if nm in mp:
            new.append(mp[nm])
        else:
            # pola umum 6.6: buang indeks port ("pcie_1_x" -> "pcie_x")
            new.append(re.sub(r"^pcie_\d+_", "pcie_", nm))
    s, e, blk = block(out, node)
    nclk = nclocks(blk)
    m = re.search(r"(\n\s*)clock-names\s*=\s*(.*?);", blk, re.S)
    ind = m.group(1).lstrip("\n")
    joined = (",\n" + ind + "\t\t").join(f'"{x}"' for x in new)
    blk2 = blk[:m.start()] + f"\n{ind}clock-names = {joined};" + blk[m.end():]
    out = out[:s] + blk2 + out[e:]
    status = "OK" if nclk == len(new) else f"TIDAK COCOK ({nclk} clocks)"
    tidak_dipetakan = [x for x in wn if x not in mp]
    print(f"{node}: {len(new)} clock-names, clocks={nclk} -> {status}; nama di luar peta cape: {tidak_dipetakan}")

open(outp, "w").write(out)
