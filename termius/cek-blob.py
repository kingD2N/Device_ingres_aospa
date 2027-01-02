#!/usr/bin/env python3
# Cek keutuhan berkas vendor (kamera, sensor, audio, modem, ...) sebelum dan sesudah build.
#
# Berkas vendor disalin apa adanya ke ROM, jadi isi yang rusak (disk/RAM server) tidak membuat build
# gagal, tapi di HP layanannya crash. Contoh 30/12/2026: satu berkas data sensor kamera depan rusak,
# semua kamera mati. Build berikutnya memakai lagi berkas rusak yang ada di out/, jadi harus dibuang.
#
#   cek-blob.py sumber <folder source>   sebelum build: berkas di source dicocokkan dengan git, yang
#                                        rusak dipulihkan dari git
#   cek-blob.py cek    <folder source>   sesudah build: hanya memeriksa out/ dan vendor.img
#   cek-blob.py bersih <folder source>   sesudah build: yang rusak dibuang (hanya di dalam out/)
#   cek-blob.py zip    <folder source> <zip ROM>
#                                        zip yang akan di-flash: semua potongan di payload.bin, lalu isi
#                                        partisi vendor. 2/1/2027: berkas kamera rusak di HP padahal dua
#                                        pemeriksaan di atas sudah ada, jadi zip akhirnya ikut diperiksa
#
# Yang dianggap rusak: isinya beda padahal ukurannya sama, atau terpotong. Berkas yang ukurannya beda
# berarti memang diganti berkas lain oleh ROM, jadi dilewati. APK ditandatangani ulang saat build, jadi yang
# dicocokkan isinya, bukan tanda tangannya.
#
# Kode keluar: 0 = utuh, 3 = ada yang rusak (sudah dipulihkan/dibuang), 4 = rusak dan tidak bisa
# dipulihkan, 2 = salah pakai.
import bz2
import glob
import hashlib
import lzma
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib
from concurrent.futures import ThreadPoolExecutor

REPO = ("vendor/xiaomi/ingres", "vendor/xiaomi/sm8450-common")
PRODUK = "out/target/product/ingres"
ANTARA = "out/soong/.intermediates/vendor/xiaomi"
PAKET = "obj/PACKAGING/target_files_intermediates"
HOST = "out/host/linux-x86/bin"
# Berkas teks boleh ditambal skrip build (misalnya tuning Dolby), jadi di source tidak dianggap rusak.
TEKS = (".xml", ".cfg", ".conf", ".config", ".rc", ".json", ".txt", ".prop", ".ini", ".sh", ".csv",
        ".policy", ".sql", ".mk", ".bp")


def sidik(path):
    """Sidik jari seperti milik git (blob), supaya bisa dicocokkan langsung dengan isi repo."""
    h = hashlib.sha1(b"blob %d\0" % os.path.getsize(path))
    with open(path, "rb") as f:
        for potong in iter(lambda: f.read(1 << 20), b""):
            h.update(potong)
    return h.hexdigest()


def banyak(fungsi, daftar):
    with ThreadPoolExecutor(max_workers=8) as ex:
        return list(ex.map(fungsi, daftar))


def isi_repo(sumber, repo):
    """(sidik git, path di dalam repo) semua berkas proprietary/."""
    keluar = subprocess.run(["git", "-C", os.path.join(sumber, repo), "ls-files", "-s", "-z", "--", "proprietary"],
                            check=True, capture_output=True).stdout.decode()
    for baris in filter(None, keluar.split("\0")):
        info, path = baris.split("\t", 1)
        mode, h, _ = info.split()
        if mode in ("100644", "100755"):
            yield h, path


def cek_sumber(sumber):
    jumlah = rusak = gagal = 0
    for repo in REPO:
        akar = os.path.join(sumber, repo)
        if not os.path.isdir(os.path.join(akar, "proprietary")):
            continue
        daftar = [(h, p) for h, p in isi_repo(sumber, repo) if not p.endswith(TEKS)]
        jumlah += len(daftar)
        kini = banyak(lambda x: sidik(os.path.join(akar, x[1])) if os.path.isfile(os.path.join(akar, x[1])) else None,
                      daftar)
        for (h, p), ada in zip(daftar, kini):
            if ada == h:
                continue
            rusak += 1
            print("  %s di source: %s/%s" % ("RUSAK" if ada else "HILANG", repo, p))
            asli = subprocess.run(["git", "-C", akar, "cat-file", "blob", h], capture_output=True)
            data = asli.stdout
            if asli.returncode or hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() != h:
                gagal += 1
                print("    di git juga rusak, repo itu harus di-sync ulang")
                continue
            tujuan = os.path.join(akar, p)
            os.makedirs(os.path.dirname(tujuan), exist_ok=True)
            mode = os.stat(tujuan).st_mode & 0o777 if ada else 0o644
            with open(tujuan + ".pulih", "wb") as f:
                f.write(data)
            os.chmod(tujuan + ".pulih", mode)
            os.replace(tujuan + ".pulih", tujuan)
            print("    dipulihkan dari git")
    if not rusak:
        print("Berkas vendor di source utuh: %d berkas diperiksa" % jumlah)
        return 0
    return 4 if gagal else 3


def isi_apk(path):
    """{nama: (CRC, ukuran)} tanpa tanda tangan. None bila APK rusak atau terpotong."""
    try:
        with zipfile.ZipFile(path) as z:
            if z.testzip():
                return None
            return {i.filename: (i.CRC, i.file_size) for i in z.infolist()
                    if not i.filename.startswith("META-INF/") and i.filename != "stamp-cert-sha256"}
    except (OSError, ValueError, EOFError, NotImplementedError, RuntimeError, zipfile.BadZipFile, zlib.error):
        return None


def beda(asli, hasil):
    """True bila hasil adalah salinan rusak dari asli. asli = (path, ukuran, sidik)."""
    path, ukuran, h = asli
    n = os.path.getsize(hasil)
    if hasil.endswith(".apk"):
        if n == ukuran and sidik(hasil) == h:
            return False
        kini = isi_apk(hasil)
        return kini is None or (n == ukuran and kini != isi_apk(path))
    if n == ukuran:
        return sidik(hasil) != h
    if n > ukuran:
        return False
    # Terpotong: isinya sama dengan bagian awal aslinya
    with open(path, "rb") as a, open(hasil, "rb") as b:
        while True:
            potong = b.read(1 << 20)
            if not potong:
                return True
            if a.read(len(potong)) != potong:
                return False


def buang(sumber, path):
    out = os.path.realpath(os.path.join(sumber, "out"))
    asli = os.path.realpath(path)
    # Pengaman: hanya di dalam out/, dan tidak pernah folder pokoknya.
    if not asli.startswith(out + os.sep) or asli.count(os.sep) - out.count(os.sep) < 4:
        return
    if os.path.isdir(asli):
        shutil.rmtree(asli, ignore_errors=True)
    elif os.path.exists(asli):
        os.remove(asli)
    print("    dibuang: " + os.path.relpath(asli, os.path.realpath(sumber)))


def cari_image(sumber):
    """vendor.img yang masuk zip ROM."""
    produk = os.path.join(sumber, PRODUK)
    calon = glob.glob(os.path.join(produk, PAKET, "*", "IMAGES", "vendor.img"))
    calon = calon or glob.glob(os.path.join(produk, "vendor.img"))
    return max(calon, key=os.path.getmtime) if calon else None


def alat(sumber, *nama):
    for n in nama:
        p = os.path.join(sumber, HOST, n)
        if os.path.isfile(p):
            return p
        if shutil.which(n):
            return shutil.which(n)
    return None


def buka_image(sumber, image, t):
    """Keluarkan isi image ke folder. None bila alatnya tidak ada atau bentuknya tidak dikenal."""
    with open(image, "rb") as f:
        kepala = f.read(1084)
    if len(kepala) < 1084:
        return None
    if struct.unpack_from("<I", kepala)[0] == 0xED26FF3A:      # sparse
        a = alat(sumber, "simg2img")
        if not a:
            return None
        penuh = os.path.join(t, "vendor.raw")
        subprocess.run([a, image, penuh], check=True, capture_output=True)
        return buka_image(sumber, penuh, t)
    isi = os.path.join(t, "isi")
    os.makedirs(isi, exist_ok=True)
    if struct.unpack_from("<H", kepala, 1080)[0] == 0xEF53:    # ext4
        a = alat(sumber, "debugfs_static", "debugfs")
        if not a:
            return None
        subprocess.run([a, "-R", "rdump / " + isi, image], check=True, capture_output=True)
    elif struct.unpack_from("<I", kepala, 1024)[0] == 0xE0F5E1E2:  # erofs
        a = alat(sumber, "fsck.erofs")
        if not a:
            return None
        subprocess.run([a, "--extract=" + isi, "--overwrite", "--no-preserve", image], check=True, capture_output=True)
    else:
        return None
    return isi


def proto(b):
    """Isi pesan protobuf: [(nomor, nilai)], nilai = angka atau bytes."""
    i, n, hasil = 0, len(b), []

    def angka(i):
        v = g = 0
        while True:
            c = b[i]
            i += 1
            v |= (c & 127) << g
            g += 7
            if c < 128:
                return v, i

    while i < n:
        kunci, i = angka(i)
        jenis = kunci & 7
        if jenis == 0:
            v, i = angka(i)
        elif jenis == 2:
            m, i = angka(i)
            v, i = b[i:i + m], i + m
        elif jenis in (1, 5):
            m = 8 if jenis == 1 else 4
            v, i = b[i:i + m], i + m
        else:
            raise ValueError("payload tidak dikenal")
        hasil.append((kunci >> 3, v))
    return hasil


def satu(pesan, nomor, bawaan=None):
    return next((v for k, v in pesan if k == nomor), bawaan)


def zstd(data):
    return subprocess.run([shutil.which("zstd"), "-dcq"], input=data, check=True, capture_output=True).stdout


# Jenis potongan payload penuh: REPLACE, REPLACE_BZ, ZERO, DISCARD, REPLACE_XZ, REPLACE_ZSTD
BUKA = {0: lambda d: d, 1: bz2.decompress, 8: lzma.decompress, 6: None, 7: None}
if shutil.which("zstd"):
    BUKA[14] = zstd


def isi_payload(f, panjang, tujuan):
    """Cocokkan semua potongan payload.bin dengan sidiknya, dan tulis partisi vendor ke tujuan.
    Hasil: (jumlah potongan, [pesan rusak], vendor tertulis)."""
    kepala = f.read(24)
    if kepala[:4] != b"CrAU":
        raise ValueError("payload tidak dikenal")
    besar, tanda = struct.unpack(">Q", kepala[12:20])[0], struct.unpack(">I", kepala[20:24])[0]
    manifes = proto(f.read(besar))
    awal, blok = 24 + besar + tanda, satu(manifes, 3, 4096)
    kerja, rusak, vendor = [], [], None
    for k, bagian in manifes:
        if k != 13:
            continue
        bagian = proto(bagian)
        nama = satu(bagian, 1, b"?").decode()
        if nama == "vendor":
            vendor = proto(satu(bagian, 7, b""))
        for k2, op in bagian:
            if k2 == 8:
                op = proto(op)
                kerja.append((satu(op, 2, 0), satu(op, 3, 0), satu(op, 1, 0), satu(op, 8), nama,
                              [proto(x) for n, x in op if n == 6]))
    kerja.sort(key=lambda x: x[0])
    bisa = vendor and all(j in BUKA for _, _, j, _, n, _ in kerja if n == "vendor")
    hasil = open(tujuan, "wb") if bisa else None
    if hasil:
        hasil.truncate(satu(vendor, 1, 0))

    def periksa(x):
        (_, _, jenis, h, nama, letak), data = x
        if data is not None and h and hashlib.sha256(data).digest() != h:
            return nama
        if hasil and nama == "vendor" and BUKA[jenis]:
            try:
                data = BUKA[jenis](data)
            except (OSError, ValueError, EOFError, lzma.LZMAError, subprocess.SubprocessError):
                return nama
            di = 0
            for e in letak:
                m = satu(e, 2, 0) * blok
                os.pwrite(hasil.fileno(), data[di:di + m], satu(e, 1, 0) * blok)
                di += m
        return None

    with ThreadPoolExecutor(max_workers=8) as ex:
        tunggu = []
        for x in kerja:
            data = None
            if x[1]:
                f.seek(awal + x[0])
                data = f.read(x[1])
                if len(data) != x[1]:
                    rusak.append(x[4] + " terpotong")
                    break
            tunggu.append(ex.submit(periksa, (x, data)))
            if len(tunggu) >= 32:      # jangan menumpuk payload di RAM
                rusak += [n for n in (tunggu.pop(0).result(),) if n]
        rusak += [n for n in (t.result() for t in tunggu) if n]
    if hasil:
        hasil.close()
        h = hashlib.sha256()
        with open(tujuan, "rb") as v:
            for potong in iter(lambda: v.read(1 << 22), b""):
                h.update(potong)
        if h.digest() != satu(vendor, 2):
            rusak.append("vendor (isi partisi tidak sama dengan catatan payload)")
    return len(kerja), sorted(set(rusak)), bool(hasil)


def berkas_asli(sumber):
    """{path di dalam proprietary/: [(path, ukuran, sidik)]} dari berkas source yang dipakai build."""
    asli = {}
    for repo in REPO:
        akar = os.path.join(sumber, repo)
        if not os.path.isdir(os.path.join(akar, "proprietary")):
            continue
        daftar = [p for p in (os.path.join(akar, p) for _, p in isi_repo(sumber, repo)) if os.path.isfile(p)]
        for p, h in zip(daftar, banyak(sidik, daftar)):
            asli.setdefault(os.path.relpath(p, os.path.join(akar, "proprietary")), []).append((p, os.path.getsize(p), h))
    return asli


def rusak_semua(calon, path):
    """True bila path salinan rusak: tidak sama dengan satu pun calon aslinya."""
    return any(beda(a, path) for a in calon) and not any(
        sidik(path) == a[2] for a in calon if a[1] == os.path.getsize(path))


def pola(hasil, asli):
    """Halaman 4 KB mana yang beda dan apa isinya sekarang, untuk mencari asal kerusakan."""
    with open(hasil, "rb") as a, open(asli, "rb") as b:
        a, b = a.read(), b.read()
    halaman = [i for i in range(0, max(len(a), len(b)), 4096) if a[i:i + 4096] != b[i:i + 4096]]
    print("    halaman 4 KB yang beda: %d (%s)" % (len(halaman), ", ".join(str(i // 4096) for i in halaman[:12])))
    isi = a[halaman[0]:halaman[0] + 4096] if halaman else b""
    if halaman and not any(isi):
        print("    isinya sekarang kosong (nol semua)")
    baris = [i for i in range(0, len(isi), 16) if any(isi[i:i + 16])]
    for i in baris[:16]:
        print("    %03x %s" % (i, isi[i:i + 16].hex(" ")))
    if len(baris) > 16:
        print("    ... %d baris lagi yang berisi" % (len(baris) - 16))


def cek_zip(sumber, zipnya):
    print("Memeriksa " + os.path.basename(zipnya))
    with tempfile.TemporaryDirectory(prefix="cek-zip.", dir=os.path.join(sumber, "out")) as t:
        gambar = os.path.join(t, "vendor.img")
        try:
            with zipfile.ZipFile(zipnya) as z:
                for i in z.infolist():
                    if i.filename != "payload.bin":
                        with z.open(i) as f:          # CRC dicocokkan zipfile saat dibaca sampai habis
                            while f.read(1 << 20):
                                pass
                with z.open("payload.bin") as f:
                    n, rusak, ada = isi_payload(f, z.getinfo("payload.bin").file_size, gambar)
        except KeyError:
            print("  (zip ini tidak memakai payload.bin, isinya tidak diperiksa)")
            return 0
        except (OSError, ValueError, IndexError, EOFError, struct.error, zipfile.BadZipFile, zlib.error) as e:
            print("  RUSAK: zip tidak bisa dibaca sampai habis (%s)" % e)
            return 3
        for x in rusak:
            print("  RUSAK di payload.bin: partisi " + x)
        m = 0
        if ada and not rusak:
            try:
                isi = buka_image(sumber, gambar, t)
            except (OSError, subprocess.SubprocessError):
                isi = None
            if isi:
                pasangan = [(a, os.path.join(isi, r[len("vendor/"):])) for r, a in berkas_asli(sumber).items()
                            if r.startswith("vendor/")]
                pasangan = [x for x in pasangan if os.path.isfile(x[1]) and not os.path.islink(x[1])]
                m = len(pasangan)
                for (calon, p), r in zip(pasangan, banyak(lambda x: rusak_semua(*x), pasangan)):
                    if r:
                        rusak.append(p)
                        print("  RUSAK di dalam zip: vendor/" + os.path.relpath(p, isi))
                        if not p.endswith(".apk"):
                            pola(p, calon[0][0])
    if rusak:
        return 3
    if not m:
        print("Potongan payload utuh (%d), tapi isi partisi vendor TIDAK bisa dibuka, jadi berkasnya belum diperiksa" % n)
        return 0
    print("Zip ROM utuh: %d potongan payload dan %d berkas vendor cocok" % (n, m))
    return 0


def cek_hasil(sumber, bersih):
    produk = os.path.join(sumber, PRODUK)
    asli, nama = {}, {}
    for repo in REPO:
        akar = os.path.join(sumber, repo)
        if not os.path.isdir(os.path.join(akar, "proprietary")):
            continue
        daftar = [os.path.join(akar, p) for _, p in isi_repo(sumber, repo)]
        daftar = [p for p in daftar if os.path.isfile(p)]
        # Dibandingkan dengan berkas source yang dipakai build (termasuk yang sudah ditambal)
        for p, h in zip(daftar, banyak(sidik, daftar)):
            data = (p, os.path.getsize(p), h)
            asli.setdefault(os.path.relpath(p, os.path.join(akar, "proprietary")), []).append(data)
            nama.setdefault(os.path.basename(p), []).append(data)

    def periksa(pasangan):
        """pasangan: [(calon asli, path hasil)]. Rusak bila tidak sama dengan satu pun calonnya."""
        def satu(x):
            calon, path = x
            hasil = [beda(a, path) for a in calon]
            cocok = [a for a in calon if a[1] == os.path.getsize(path)]
            return any(hasil) and not any(sidik(path) == a[2] for a in cocok)
        return [p for (_, p), r in zip(pasangan, banyak(satu, pasangan)) if r]

    rusak = 0
    # 1. Yang sudah tersusun di folder partisi
    pasangan = [(a, os.path.join(produk, r)) for r, a in asli.items()]
    pasangan = [x for x in pasangan if os.path.isfile(x[1]) and not os.path.islink(x[1])]
    jumlah = len(pasangan)
    for p in periksa(pasangan):
        rusak += 1
        print("  RUSAK di ROM: " + os.path.relpath(p, produk))
        if bersih:
            buang(sumber, p)
    # 2. Salinan antara, sumber dari yang nomor 1
    pasangan = []
    for d, _, berkas in os.walk(os.path.join(sumber, ANTARA)):
        for b in berkas:
            p = os.path.join(d, b)
            if b in nama and os.path.isfile(p) and not os.path.islink(p):
                pasangan.append((nama[b], p))
    jumlah += len(pasangan)
    for p in periksa(pasangan):
        rusak += 1
        print("  RUSAK di hasil antara: " + os.path.relpath(p, os.path.join(sumber, "out")))
        if bersih:
            buang(sumber, p)
    # 3. Isi vendor.img yang masuk zip
    image, n = cari_image(sumber), 0
    if image:
        with tempfile.TemporaryDirectory(prefix="cek-blob.", dir=os.path.join(sumber, "out")) as t:
            try:
                isi = buka_image(sumber, image, t)
            except (OSError, subprocess.SubprocessError):
                isi = None
            if isi:
                pasangan = [(a, os.path.join(isi, r[len("vendor/"):])) for r, a in asli.items() if r.startswith("vendor/")]
                pasangan = [x for x in pasangan if os.path.isfile(x[1]) and not os.path.islink(x[1])]
                n = len(pasangan)
                salah = periksa(pasangan)
                rusak += len(salah)
                for p in salah:
                    print("  RUSAK di vendor.img: " + os.path.relpath(p, isi))
                if salah and bersih:
                    buang(sumber, os.path.join(produk, "vendor.img"))
                    buang(sumber, os.path.join(produk, PAKET))
    if not n:
        print("  (vendor.img tidak bisa dibuka, hanya folder hasil build yang diperiksa)")
    if not rusak:
        print("Berkas vendor di ROM utuh: %d berkas diperiksa, %d di vendor.img" % (jumlah, n))
        return 0
    print("%d berkas vendor rusak" % rusak)
    return 3


def main():
    if len(sys.argv) != (4 if sys.argv[1:2] == ["zip"] else 3) or sys.argv[1] not in ("sumber", "cek", "bersih", "zip") \
            or not os.path.isdir(sys.argv[2]):
        print("pemakaian: cek-blob.py sumber|cek|bersih <folder source>, atau zip <folder source> <zip ROM>", file=sys.stderr)
        return 2
    mode, sumber = sys.argv[1], os.path.abspath(sys.argv[2])
    if mode == "zip":
        return cek_zip(sumber, sys.argv[3])
    if mode == "sumber":
        return cek_sumber(sumber)
    if not os.path.isdir(os.path.join(sumber, PRODUK)):
        print("belum ada hasil build di " + PRODUK, file=sys.stderr)
        return 2
    return cek_hasil(sumber, mode == "bersih")


if __name__ == "__main__":
    sys.exit(main())
