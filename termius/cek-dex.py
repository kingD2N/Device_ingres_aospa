#!/usr/bin/env python3
# Cek keutuhan kode (dex) semua APK hasil build, termasuk yang ada di dalam apex.
#
# Isi dex yang rusak (disk/RAM server, build yang terputus) tidak membuat build gagal, tapi aplikasinya
# berhenti terus di HP: "Failure to verify dex file ... Bad checksum". Build berikutnya memakai lagi
# berkas rusak itu, jadi berkasnya harus dibuang supaya dibuat ulang.
#
#   cek-dex.py cek    <folder source>    hanya memeriksa
#   cek-dex.py bersih <folder source>    buang hasil build modul yang rusak (hanya di dalam out/)
#
# Kode keluar: 0 = utuh, 3 = ada yang rusak (mode bersih: sudah dibuang, tinggal build ulang), 2 = salah pakai.
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib
from concurrent.futures import ThreadPoolExecutor

PRODUK = "out/target/product/ingres"
PARTISI = ("system", "system_ext", "product", "vendor", "odm")
ANTARA = "out/soong/.intermediates"
HOST = "out/host/linux-x86/bin"


def dex_utuh(data):
    """True bila checksum di kepala dex cocok dengan isinya (termasuk dex 041 yang berisi beberapa dex)."""
    pos = 0
    while pos < len(data):
        if len(data) - pos < 0x70 or data[pos:pos + 4] != b"dex\n":
            return False
        checksum, = struct.unpack_from("<I", data, pos + 8)
        ukuran, = struct.unpack_from("<I", data, pos + 32)
        if ukuran < 0x70 or pos + ukuran > len(data):
            return False
        if zlib.adler32(memoryview(data)[pos + 12:pos + ukuran]) != checksum:
            return False
        pos += ukuran
    return True


def apk_rusak(path):
    """Nama dex pertama yang rusak, atau None. Berkas yang bukan zip atau tanpa dex dilewati."""
    try:
        with zipfile.ZipFile(path) as z:
            for nama in z.namelist():
                if nama.startswith("classes") and nama.endswith(".dex"):
                    try:
                        data = z.read(nama)
                    except (zipfile.BadZipFile, zlib.error, EOFError):
                        return nama
                    if data and not dex_utuh(data):
                        return nama
    except (OSError, zipfile.BadZipFile):
        return None
    return None


def semua_apk(folder):
    for d, _, berkas in os.walk(folder):
        for b in berkas:
            if b.endswith(".apk"):
                p = os.path.join(d, b)
                if os.path.isfile(p) and not os.path.islink(p):
                    yield p


def periksa(daftar):
    daftar = list(daftar)
    with ThreadPoolExecutor(max_workers=8) as ex:
        return len(daftar), [(p, r) for p, r in zip(daftar, ex.map(apk_rusak, daftar)) if r]


def buka_apex(sumber, tujuan):
    """Keluarkan isi apex jadi dengan deapexer hasil build. Tanpa alatnya: daftar kosong."""
    alat = {n: os.path.join(sumber, HOST, n) for n in ("deapexer", "debugfs_static", "fsck.erofs")}
    if not all(os.path.isfile(a) for a in alat.values()):
        return []
    dasar = [alat["deapexer"], "--debugfs_path", alat["debugfs_static"], "--fsckerofs_path", alat["fsck.erofs"]]
    hasil = []
    for part in PARTISI:
        d = os.path.join(sumber, PRODUK, part, "apex")
        for b in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            nama, akhiran = os.path.splitext(b)
            berkas = os.path.join(d, b)
            if akhiran not in (".apex", ".capex") or not os.path.isfile(berkas):
                continue
            keluar = os.path.join(tujuan, nama)
            try:
                if akhiran == ".capex":
                    asli = keluar + ".apex"
                    subprocess.run(dasar + ["decompress", "--input", berkas, "--output", asli],
                                   check=True, capture_output=True, timeout=300)
                    berkas = asli
                subprocess.run(dasar + ["extract", berkas, keluar], check=True, capture_output=True, timeout=300)
                hasil.append((nama, keluar))
            except (OSError, subprocess.SubprocessError):
                pass
    return hasil


def buang(sumber, path):
    out = os.path.realpath(os.path.join(sumber, "out"))
    asli = os.path.realpath(path)
    # Pengaman: hanya di dalam out/, dan tidak pernah folder pokoknya.
    if not asli.startswith(out + os.sep) or asli.count(os.sep) - out.count(os.sep) < 3:
        return
    if os.path.isdir(asli):
        shutil.rmtree(asli, ignore_errors=True)
    elif os.path.exists(asli):
        os.remove(asli)
    print("    dibuang: " + os.path.relpath(asli, os.path.realpath(sumber)))


def folder_modul(sumber, nama):
    """Folder hasil antara modul bernama persis itu."""
    akar = os.path.join(sumber, ANTARA)
    batas = akar.count(os.sep) + 9
    for d, sub, _ in os.walk(akar):
        if d.count(os.sep) >= batas:
            sub[:] = []
            continue
        for s in [s for s in sub if s in nama]:
            sub.remove(s)
            yield os.path.join(d, s)
    for n in nama:
        p = os.path.join(sumber, PRODUK, "obj/APPS", n + "_intermediates")
        if os.path.isdir(p):
            yield p


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("cek", "bersih") \
            or not os.path.isdir(os.path.join(sys.argv[2], "out")):
        print("pemakaian: cek-dex.py cek|bersih <folder source yang punya out/>", file=sys.stderr)
        return 2
    bersih, sumber = sys.argv[1] == "bersih", os.path.abspath(sys.argv[2])
    produk = os.path.join(sumber, PRODUK)
    modul, apex, staged = set(), set(), set()

    def catat(path, dex, label):
        app = os.path.splitext(os.path.basename(path))[0]
        modul.add(app)
        print("  RUSAK: %s (%s)" % (label, dex))

    jumlah, rusak = periksa(p for part in PARTISI for p in semua_apk(os.path.join(produk, part)))
    for p, dex in rusak:
        staged.add(p)
        catat(p, dex, os.path.relpath(p, produk))
    # Salinan isi apex dan hasil antara modul Android.
    n, rusak = periksa(list(semua_apk(os.path.join(produk, "apex")))
                       + list(semua_apk(os.path.join(sumber, ANTARA, "packages/modules"))))
    jumlah += n
    for p, dex in rusak:
        rel = os.path.relpath(p, os.path.join(produk, "apex"))
        if not rel.startswith(".."):
            apex.add(rel.split(os.sep)[0])
        catat(p, dex, os.path.relpath(p, os.path.join(sumber, "out")))
    # Isi apex yang benar-benar masuk ROM.
    with tempfile.TemporaryDirectory(prefix="cek-dex.") as t:
        for nama, isi in buka_apex(sumber, t):
            n, rusak = periksa(semua_apk(isi))
            jumlah += n
            for p, dex in rusak:
                apex.add(nama)
                catat(p, dex, nama + "/" + os.path.relpath(p, isi))

    if not modul:
        print("Kode aplikasi utuh: %d APK diperiksa" % jumlah)
        return 0
    print("%d APK diperiksa, aplikasi rusak: %s" % (jumlah, ", ".join(sorted(modul))))
    if bersih:
        # Apex dari aplikasi yang hanya ketahuan rusak di hasil antara.
        d = os.path.join(produk, "apex")
        for a in os.listdir(d) if os.path.isdir(d) else []:
            for p in semua_apk(os.path.join(d, a)):
                if os.path.splitext(os.path.basename(p))[0] in modul:
                    apex.add(a)
        for p in sorted(staged):
            buang(sumber, p)
        for a in sorted(apex):
            buang(sumber, os.path.join(d, a))
            for part in PARTISI:
                for akhiran in (".apex", ".capex"):
                    p = os.path.join(produk, part, "apex", a + akhiran)
                    if os.path.isfile(p):
                        buang(sumber, p)
        for p in sorted(folder_modul(sumber, modul | apex)):
            buang(sumber, p)
    return 3


if __name__ == "__main__":
    sys.exit(main())
