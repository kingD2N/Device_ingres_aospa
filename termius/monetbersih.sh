#!/system/bin/sh
# monetbersih: membersihkan sisa ColorBlendr dan Iconify yang masih menimpa warna sistem (25/12/2026).
# Jalankan di MT Manager setelah su. Yang diubah HANYA yang bernama ColorBlendr / Iconify:
#   1. overlay-nya dimatikan lalu dilepas dari daftar sistem
#   2. paket sisa IconifyComponent*.overlay dicopot
#   3. berkas sisanya dihapus (resource-cache dan folder kosong di Android/data)
# Catatan sebelum/sesudah: /sdcard/Download/monetbersih.txt

LOG=/sdcard/Download/monetbersih.txt
[ "$(id -u)" = 0 ] || { echo "Jalankan su dulu."; exit 1; }
POLA='iconifycomponent|com\.drdisagree\.(colorblendr|iconify)'

daftar() { cmd overlay list --user 0 2>/dev/null | cat | grep -E '^(\[.\]|---) ' | grep -iE "$POLA" | sort -u; }
sisa() { daftar | grep -c .; }

{ echo "monetbersih $(date)"; echo "--- sebelum"; daftar; } > "$LOG"

echo "1/3 Mematikan overlay..."
daftar | grep '^\[x\]' | cut -c5- | while read -r o; do
    cmd overlay disable --user 0 "$o" </dev/null >> "$LOG" 2>&1 && echo "   mati: $o"
done

# Overlay buatan hanya bisa dilepas lewat kode (sumber: termius/src/LepasOverlay.java).
D=/data/local/tmp/lepasoverlay.dex
base64 -d > "$D" <<'DEX'
ZGV4CjAzOQCgWYipnoYQ4P2CBsZHNhSNMIH5CIDFW74MCAAAcAAAAHhWNBIAAAAAAAAAAGwHAAAsAAAAcAAAABAAAAAgAQAADwAA
AGABAAABAAAAFAIAABMAAAAcAgAAAQAAALQCAAA4BQAA1AIAAF4EAABiBAAAZQQAAG0EAABwBAAAdAQAAHcEAAB7BAAAgAQAAIQE
AACUBAAAvwQAAOUEAAANBQAARQUAAHUFAACLBQAAqAUAALsFAADSBQAA5gUAAPoFAAAVBgAAKQYAACwGAAAwBgAANQYAAEoGAABS
BgAAXwYAAGYGAABuBgAAeQYAAIQGAACQBgAAmQYAAJ8GAACkBgAArQYAALYGAADBBgAAywYAAOgGAADxBgAAAwAAAAkAAAAKAAAA
CwAAAAwAAAANAAAADgAAAA8AAAAQAAAAEgAAABMAAAAUAAAAFQAAABYAAAAXAAAAGgAAAAQAAAAAAAAAGAQAAAgAAAADAAAAIAQA
AAgAAAAFAAAAKAQAAAUAAAAGAAAAAAAAAAgAAAAHAAAAMAQAAAUAAAALAAAAAAAAAAYAAAALAAAAGAQAAAcAAAALAAAAOAQAAAgA
AAALAAAAQAQAAAgAAAAMAAAAMAQAABcAAAAOAAAAAAAAABgAAAAOAAAASAQAABgAAAAOAAAAMAQAABkAAAAOAAAAUAQAABgAAAAO
AAAAWAQAAA0ACQAkAAAAAQAKAAIAAAABAA4AIwAAAAIAAQAcAAAAAwALAB4AAAAEAA0AAgAAAAUACgACAAAABQADAB0AAAAFAAIA
KQAAAAgABAAhAAAACQAMACYAAAAKAAoAAgAAAAsAAAAiAAAACwAGACcAAAALAAcAJwAAAAsACAAqAAAADAAKAAIAAAAMAAwAAgAA
AAwACQAbAAAADAAFACgAAAABAAAAEQAAAAoAAAAAAAAAEQAAAAAAAABbBwAAAAAAAAEAAQABAAAABwQAAAQAAABwEAoAAAAOAAoA
AQADAAEACwQAAH8AAAAaACUAcRAIAAAADABxEAIAAAAMACGREgIBIzUTcQBGBAkDEwU6AG4gCwBUAAoFPAUDAChiIgYEAG4wDQAk
BQwH2AUFAW4gDABUAAwFcDAEAHYFIgUFAHAQBQAFAG4gBwBlAAwFbhAGAAUADAVyIAMAUABiBQAAIgYMAHAQDwAGABoHHwBuIBEA
dgAMBm4gEQBGAAwGbhASAAYADAZuIAkAZQAoKg0FYgYAAHEQDgAFAAwFIgcMABoIIABwIBAAhwBuIBEARwAMBBoHAABuIBEAdAAM
BG4gEQBUAAwEGgUBAG4gEQBUAAwEbhASAAQADARuIAkARgDYAwMBKJAOAAAAGgAAADcAAQABAFIQAA4AEgEADqWWevD/ARoQAAEA
AAAAAAAAAQAAAAcAAAABAAAABAAAAAEAAAALAAAAAgAAAAAAAAABAAAACgAAAAEAAAAGAAAAAgAAAAsACwABAAAADwACICgAASkA
Bjxpbml0PgABSQACSUkAAUwAAkxJAANMSUkAAkxMAA5MTGVwYXNPdmVybGF5OwApTGFuZHJvaWQvY29udGVudC9vbS9JT3Zlcmxh
eU1hbmFnZXIkU3R1YjsAJExhbmRyb2lkL2NvbnRlbnQvb20vSU92ZXJsYXlNYW5hZ2VyOwAmTGFuZHJvaWQvY29udGVudC9vbS9P
dmVybGF5SWRlbnRpZmllcjsANkxhbmRyb2lkL2NvbnRlbnQvb20vT3ZlcmxheU1hbmFnZXJUcmFuc2FjdGlvbiRCdWlsZGVyOwAu
TGFuZHJvaWQvY29udGVudC9vbS9PdmVybGF5TWFuYWdlclRyYW5zYWN0aW9uOwAUTGFuZHJvaWQvb3MvSUJpbmRlcjsAG0xhbmRy
b2lkL29zL1NlcnZpY2VNYW5hZ2VyOwARTGVwYXNPdmVybGF5LmphdmEAFUxqYXZhL2lvL1ByaW50U3RyZWFtOwASTGphdmEvbGFu
Zy9PYmplY3Q7ABJMamF2YS9sYW5nL1N0cmluZzsAGUxqYXZhL2xhbmcvU3RyaW5nQnVpbGRlcjsAEkxqYXZhL2xhbmcvU3lzdGVt
OwABVgACVkwAA1ZMTAATW0xqYXZhL2xhbmcvU3RyaW5nOwAGYXBwZW5kAAthc0ludGVyZmFjZQAFYnVpbGQABmNvbW1pdAAJZGls
ZXBhczogAAlnYWdhbCAgOiAACmdldFNlcnZpY2UAB2luZGV4T2YABG1haW4AA291dAAHb3ZlcmxheQAHcHJpbnRsbgAJc3Vic3Ry
aW5nAAh0b1N0cmluZwAbdW5yZWdpc3RlckZhYnJpY2F0ZWRPdmVybGF5AAd2YWx1ZU9mAGh+fkQ4eyJiYWNrZW5kIjoiZGV4Iiwi
Y29tcGlsYXRpb24tbW9kZSI6InJlbGVhc2UiLCJoYXMtY2hlY2tzdW1zIjpmYWxzZSwibWluLWFwaSI6MzMsInZlcnNpb24iOiI4
LjkuMzUifQAAAAIAAIGABNQFAQnsBQAAAA0AAAAAAAAAAQAAAAAAAAABAAAALAAAAHAAAAACAAAAEAAAACABAAADAAAADwAAAGAB
AAAEAAAAAQAAABQCAAAFAAAAEwAAABwCAAAGAAAAAQAAALQCAAABIAAAAgAAANQCAAADIAAAAgAAAAcEAAABEAAACQAAABgEAAAC
IAAALAAAAF4EAAAAIAAAAQAAAFsHAAAAEAAAAQAAAGwHAAA=
DEX
chmod 644 "$D"
set --
for o in $(daftar | cut -c5- | grep ':'); do set -- "$@" "$o"; done
[ $# -gt 0 ] && CLASSPATH="$D" app_process /system/bin LepasOverlay "$@" </dev/null 2>&1 | tee -a "$LOG" | sed 's/^/   /'
rm -f "$D"

echo "2/3 Mencopot paket sisa Iconify..."
for p in $(pm list packages 2>/dev/null | cat | sed 's/^package://' | grep -E '^IconifyComponent[A-Za-z0-9]*\.overlay$'); do
    echo "   $p: $(pm uninstall "$p" 2>&1 </dev/null | cat | head -n 1)" | tee -a "$LOG"
done

echo "3/3 Menghapus berkas sisa..."
if daftar | grep -q '^\[x\]'; then
    echo "   dilewati, masih ada overlay yang menyala"
else
    n=0
    for f in /data/resource-cache/android-com.drdisagree.colorblendr*.frro \
        /data/resource-cache/data@resource-cache@android-com.drdisagree.colorblendr*.frro@idmap \
        /data/resource-cache/*IconifyComponent*@idmap; do
        [ -f "$f" ] && rm -f "$f" && n=$((n + 1))
    done
    for d in /sdcard/Android/data/IconifyComponent*.overlay; do
        [ -d "$d" ] && rm -r "$d" && n=$((n + 1))
    done
    echo "   $n berkas/folder" | tee -a "$LOG"
fi

{ echo "--- sesudah"; daftar; } >> "$LOG"
echo ""
if [ "$(sisa)" = 0 ]; then
    echo "=> BERSIH. Mulai ulang HP sekali."
elif daftar | grep -q '^\[x\]'; then
    echo "=> MASIH ADA yang menyala. Kirim Download/monetbersih.txt"
else
    echo "=> Semua sisa sudah MATI (tidak menimpa warna lagi). Mulai ulang HP sekali."
fi
