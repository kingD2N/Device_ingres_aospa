#!/usr/bin/env python3
"""bootargs waipio 6.6 + target dtb/dtbo ingres di Makefile & platform_map.bzl."""
import re

Q = "/home/claude/k66/dt66/qcom"

# 1) bootargs: versi 6.6 (tanpa console) + irqaffinity=0-3 dari Xiaomi 5.10
p = f"{Q}/waipio.dtsi"
t = open(p).read()
m = re.search(r'bootargs = "([^"]*)"', t)
args = m.group(1)
if "irqaffinity=" not in args:
    args += " irqaffinity=0-3"
t = t[:m.start(1)] + args + t[m.end(1):]
open(p, "w").write(t)
print("bootargs:", args)

# 2) Makefile: base waipio + overlay tunggal ingres
p = f"{Q}/Makefile"
t = open(p).read()
if "WAIPIO_BASE_DTB" not in t:
    block = """WAIPIO_BASE_DTB += waipio.dtb waipio-v2.dtb waipiop.dtb waipiop-v2.dtb

# POCO F4 GT / Redmi K50G (ingres): satu overlay (papan + audio + layar + kamera)
WAIPIO_BOARDS += \\
		ingres-sm8450-overlay.dtbo

waipio-dtb-$(CONFIG_ARCH_WAIPIO) += \\
	$(call add-overlays, $(WAIPIO_BOARDS),$(WAIPIO_BASE_DTB))
dtb-y += $(waipio-dtb-y)

"""
    anchor = "CAPE_BASE_DTB +="
    assert anchor in t
    t = t.replace(anchor, block + anchor, 1)
    open(p, "w").write(t)
    print("Makefile: target waipio + ingres ditambahkan")

# 3) platform_map.bzl: target kleaf "waipio" -> dtb waipio + overlay ingres (cape dihapus)
p = f"{Q}/platform_map.bzl"
t = open(p).read()
new = '''    "waipio": {
        "dtb_list": [
            # POCO F4 GT / Redmi K50G (ingres) - SM8450
            {"name": "waipio.dtb"},
            {"name": "waipio-v2.dtb"},
            {
                "name": "waipiop.dtb",
                "apq": True,
            },
            {
                "name": "waipiop-v2.dtb",
                "apq": True,
            },
        ],
        "dtbo_list": [
            {"name": "ingres-sm8450-overlay.dtbo"},
        ],
    },
}'''
t2 = re.sub(r'    "waipio": \{.*?\n    \},\n\}', new, t, flags=re.S)
assert t2 != t, "blok waipio di platform_map tidak ketemu"
open(p, "w").write(t2)
print("platform_map.bzl: target waipio -> ingres")
