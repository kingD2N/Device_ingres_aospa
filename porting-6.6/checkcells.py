#!/usr/bin/env python3
"""Cek konsistensi <prop> vs <prop>-names di DTB hasil decompile (dtc -O dts).

checkcells.py file.dts  -> daftar node yang jumlah entri != jumlah nama
"""
import re
import sys

PAIRS = {
    "clocks": ("clock-names", "#clock-cells"),
    "resets": ("reset-names", "#reset-cells"),
    "interconnects": ("interconnect-names", "#interconnect-cells"),
    "power-domains": ("power-domain-names", "#power-domain-cells"),
    "io-channels": ("io-channel-names", "#io-channel-cells"),
    "dmas": ("dma-names", "#dma-cells"),
}

text = open(sys.argv[1]).read()
# kumpulkan node: path -> {prop: raw}
nodes = {}
stack = []
for line in text.splitlines():
    s = line.strip()
    m = re.match(r"([^\s{}]+)\s*\{$", s)
    if m:
        stack.append(m.group(1))
        nodes.setdefault("/".join(stack), {})
        continue
    if s == "};":
        if stack:
            stack.pop()
        continue
    m = re.match(r"([#A-Za-z0-9,._+-]+)\s*=\s*(.*);$", s)
    if m and stack:
        nodes["/".join(stack)][m.group(1)] = m.group(2)

cells = {}
for path, props in nodes.items():
    if "phandle" in props:
        ph = int(re.findall(r"0x[0-9a-f]+|\d+", props["phandle"])[0], 0)
        cells[ph] = props


def count_entries(raw, cellprop):
    nums = [int(x, 0) for x in re.findall(r"0x[0-9a-fA-F]+|\b\d+\b", raw)]
    i = n = 0
    while i < len(nums):
        prov = cells.get(nums[i])
        if prov is None or cellprop not in prov:
            return None
        c = int(re.findall(r"0x[0-9a-f]+|\d+", prov[cellprop])[0], 0)
        i += 1 + c
        n += 1
    return n


bad = 0
for path, props in sorted(nodes.items()):
    if props.get("status", '"okay"').strip('"') in ("disabled",):
        continue
    for p, (pn, cellprop) in PAIRS.items():
        if p in props and pn in props:
            n = count_entries(props[p], cellprop)
            k = sum(len(x.split("\\0")) for x in re.findall(r'"([^"]*)"', props[pn]))
            if n is not None and (n != 2 * k if p == 'interconnects' else n != k):
                bad += 1
                print(f"{path}: {p}={n} {pn}={k}")
print(f"jumlah masalah: {bad}")
