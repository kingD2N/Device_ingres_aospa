#!/bin/bash
# Cadangkan berkas besar GApps EvoX (vendor/gms) ke satu berkas tar, lalu upload ke GoFile.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/cadangan-gapps.sh)
#
# Pelengkap cadangan-evox.sh. Fork hanya berisi penunjuk Git LFS; isi berkasnya (Velvet, Photos, Maps, dan
# lainnya, sekitar 1,1 GB) tetap milik repo EvoX dan bisa ikut hilang. Skrip ini mengambil isinya dari source
# di server dan mencocokkan sha256 tiap berkas dengan penunjuknya, jadi yang tersimpan pasti utuh.
#
# Kunci tanda tangan TIDAK ikut. Untuk itu pakai server-tools.sh backup.
#
#   SRC=~/evox         folder source EvoX
#   GOFILE=0           hanya membuat tar, tanpa upload
set -uo pipefail
cd ~ || exit 1

SRC=${SRC:-$HOME/evox}
GMS=$SRC/vendor/gms
OUT=${OUT:-$HOME/cadangan-evox}
info() { printf '\033[1;34m[..]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[!!]\033[0m %s\n' "$*" >&2; }

[ -d "$GMS" ] || { err "Folder $GMS tidak ada"; exit 1; }
REV=$(git -C "$GMS" rev-parse --short=7 HEAD 2>/dev/null) || { err "$GMS bukan repo git"; exit 1; }
mkdir -p "$OUT" || exit 1
T=$(mktemp -d "$OUT/.kerja.XXXXXX") || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/isi/vendor/gms"

# ------------------------------------------------- daftar berkas LFS
# Penunjuk LFS selalu kecil dan diawali baris "version https://git-lfs".
info "Mencari berkas besar GApps di $GMS ($REV)"
: > "$T/daftar"
while IFS=$'\t' read -r meta f; do
    read -r _ _ blob ukuran <<<"$meta"
    [ "$ukuran" -lt 400 ] 2>/dev/null || continue
    p=$(git -C "$GMS" cat-file blob "$blob" | tr -d '\0')
    [[ $p == "version https://git-lfs"* ]] || continue
    oid=$(sed -n 's/^oid sha256://p' <<<"$p")
    [ "${#oid}" = 64 ] && printf '%s  %s\n' "$oid" "$f" >> "$T/daftar"
done < <(git -C "$GMS" -c core.quotePath=false ls-tree -r -l HEAD)
JML=$(wc -l < "$T/daftar")
[ "$JML" -gt 0 ] || { err "Tidak ada berkas LFS di $GMS"; exit 1; }
ok "$JML berkas"

# ------------------------------------------------- salin dan cocokkan
sha() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
kurang=()
while read -r oid f; do
    tujuan="$T/isi/vendor/gms/$f"; mkdir -p "$(dirname "$tujuan")"
    if [ "$(sha "$GMS/$f")" = "$oid" ]; then
        ln "$GMS/$f" "$tujuan" 2>/dev/null || cp "$GMS/$f" "$tujuan"
    else
        # di source masih berupa penunjuk atau sudah diubah: ambil dari simpanan LFS
        git -C "$GMS" cat-file blob "HEAD:$f" | (cd "$GMS" && git lfs smudge "$f" 2>/dev/null) > "$tujuan"
        if [ "$(sha "$tujuan")" != "$oid" ]; then rm -f "$tujuan"; kurang+=("$f"); continue; fi
    fi
    printf '  %5s  %s\n' "$(du -hL "$tujuan" | cut -f1)" "$(basename "$f")"
done < "$T/daftar"
[ "${#kurang[@]}" -lt "$JML" ] || { err "Tidak ada satu pun berkas yang utuh"; exit 1; }

(cd "$T/isi" && find vendor -type f -print0 | sort -z | xargs -0 sha256sum) > "$T/isi/gapps-evox.sha256"
# daftar versi source, kecuali yang memuat token di alamatnya
for x in "$HOME"/evox-cnb-*.xml; do
    [ -f "$x" ] && ! grep -qE '://[^/"]*@' "$x" && cp "$x" "$T/isi/"
done
cat > "$T/isi/gapps-evox-BACA.txt" <<EOF
Berkas besar GApps EvoX, vendor/gms commit $REV.

Memulihkan ke source EvoX:
  GIT_LFS_SKIP_SMUDGE=1 repo sync ...        (kalau unduhan LFS dari GitHub gagal)
  tar -xf NAMA-BERKAS.tar -C ~/evox
  cd ~/evox && sha256sum -c gapps-evox.sha256
EOF

HASIL="$OUT/gapps-evox-$REV.tar"
[ "${#kurang[@]}" = 0 ] || HASIL="$OUT/gapps-evox-$REV-kurang.tar"   # jangan menimpa cadangan yang lengkap
info "Membuat $(basename "$HASIL")"
tar -C "$T/isi" --owner=0 --group=0 -cf "$HASIL.tmp" . || { err "tar gagal"; rm -f "$HASIL.tmp"; exit 1; }
mv -f "$HASIL.tmp" "$HASIL"

# baca ulang isi tar, bukan hanya percaya pada proses menulisnya
mkdir "$T/uji"
tar -C "$T/uji" -xf "$HASIL" && (cd "$T/uji" && sha256sum -c --quiet gapps-evox.sha256) \
    || { err "Isi tar tidak cocok, jangan dipakai"; exit 1; }
ok "$((JML - ${#kurang[@]})) dari $JML berkas utuh, $(du -h "$HASIL" | cut -f1): $HASIL"
[ "${#kurang[@]}" = 0 ] || err "Tidak ada isinya di server: ${kurang[*]}"

[ "${GOFILE:-1}" = 1 ] || exit 0

# ------------------------------------------------- GoFile
info "Upload ke GoFile"
resp=""
for h in upload upload-ap-sgp upload-ap-hkg upload-eu-par upload-na-phx; do
    resp=$(curl -sS --retry 3 --retry-delay 10 --connect-timeout 30 -F "file=@$HASIL" "https://$h.gofile.io/uploadfile" 2>&1)
    case "$resp" in *'"status":"ok"'*) break ;; esac
    err "GoFile $h gagal, coba server lain: $(printf '%s' "$resp" | tr '\n' ' ' | head -c 160)"
    sleep "${JEDA:-5}"
done
LINK=$(python3 -c 'import json,sys
d=json.loads(sys.argv[1])
print(d["data"]["downloadPage"] if d.get("status")=="ok" else "")' "$resp" 2>/dev/null)
[ -n "$LINK" ] || { err "Upload gagal. Berkasnya tetap ada di $HASIL, jalankan lagi skrip ini."; exit 1; }
echo
ok "SELESAI: $LINK"
echo "Download ke HP. GoFile gratis menghapus berkas yang lama tidak diunduh."
echo "sha256: $(sha "$HASIL")"
[ "${#kurang[@]}" = 0 ]
