#!/bin/bash
# Simpan cadangan GApps EvoX (hasil cadangan-gapps.sh) di GitHub Release, supaya punya link yang tidak kedaluwarsa.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/gapps-link.sh)
#   ... gapps-link.sh) pulihkan     # ambil dari link itu lalu pasang ke ~/evox/vendor/gms (server baru)
#
# Repo tujuannya PRIVATE (dibuat otomatis): isinya aplikasi milik Google, jadi hanya pemilik organisasi yang
# bisa membuka linknya. Login GitHub memakai kode di browser HP. Tokennya hanya disimpan di folder sementara
# dan dihapus saat skrip selesai. Aman diulang.
#
#   REPO=EvoX-Backup-D2N/gapps-evox   repo tujuan
#   SRC=~/evox                        folder source EvoX (untuk pulihkan)
set -uo pipefail
cd ~ || exit 1

REPO=${REPO:-EvoX-Backup-D2N/gapps-evox}
SRC=${SRC:-$HOME/evox}
OUT=${OUT:-$HOME/cadangan-evox}
info() { printf '\033[1;34m[..]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[!!]\033[0m %s\n' "$*" >&2; }
AKSI=${1:-simpan}
case "$AKSI" in simpan|pulihkan) ;; *) err "Perintah tidak dikenal: $AKSI (pilihan: pulihkan, atau kosong)"; exit 1 ;; esac

mkdir -p "$OUT" || exit 1
umask 077
T=$(mktemp -d) || exit 1
export GH_CONFIG_DIR="$T/gh" GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_TERMINAL_PROMPT=0 GH_NO_UPDATE_NOTIFIER=1
export GH_BROWSER=true   # server tidak punya browser; tanpa ini gh membuka lynx dan menutupi kode login
unset GH_TOKEN GITHUB_TOKEN GH_PROMPT_DISABLED
beres() { [ -n "${GH:-}" ] && "$GH" auth logout --hostname github.com >/dev/null 2>&1; rm -rf "$T"; }
trap beres EXIT
trap 'exit 130' INT TERM

siapkan_gh() {
    GH=$(command -v gh || true)
    [ -n "$GH" ] && return 0
    info "Mengunduh alat resmi GitHub (gh)"
    local v a
    v=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/cli/cli/releases/latest) || return 1
    v=${v##*/v}
    case "$(uname -m)" in aarch64) a=arm64 ;; *) a=amd64 ;; esac
    a=gh_${v}_linux_$a
    curl -fsSL -o "$T/$a.tar.gz" "https://github.com/cli/cli/releases/download/v$v/$a.tar.gz" || return 1
    curl -fsSL "https://github.com/cli/cli/releases/download/v$v/gh_${v}_checksums.txt" | grep " $a.tar.gz\$" > "$T/sum" || return 1
    (cd "$T" && sha256sum -c --quiet sum && tar xzf "$a.tar.gz") || return 1
    GH="$T/$a/bin/gh"
}
login() {
    siapkan_gh || { err "gh gagal diunduh"; exit 1; }
    info "Login GitHub: salin kode yang muncul, tekan Enter, lalu buka https://github.com/login/device di browser HP"
    "$GH" auth login --hostname github.com --git-protocol https --web --scopes read:org <"${TTY:-/dev/tty}" || { err "Login gagal"; exit 1; }
}
sha() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
# isi tar cocok dengan daftar sha256 yang ada di dalamnya
utuh() { rm -rf "$T/uji"; mkdir "$T/uji" && tar -C "$T/uji" -xf "$1" 2>/dev/null && (cd "$T/uji" && sha256sum -c --quiet gapps-evox.sha256 >/dev/null 2>&1); }
# ukuran<TAB>sha256 berkas yang tersimpan di release
tersimpan() { "$GH" api "repos/$REPO/releases/tags/$1" --jq ".assets[] | select(.name==\"$2\" and .state==\"uploaded\") | [.size, (.digest // \"\")] | @tsv" 2>/dev/null; }
terbaru() { local f h=""; for f in "$OUT"/gapps-evox-*.tar; do case "$f" in *-kurang.tar) continue ;; esac; [ -f "$f" ] && { [ -z "$h" ] || [ "$f" -nt "$h" ]; } && h=$f; done; printf '%s' "$h"; }

if [ "$AKSI" = pulihkan ]; then
    [ -d "$SRC/vendor/gms" ] || { err "Folder $SRC/vendor/gms tidak ada. Sync source EvoX dulu."; exit 1; }
    login
    info "Mengunduh cadangan GApps dari $REPO"
    mkdir "$T/unduh"
    "$GH" release download -R "$REPO" -p 'gapps-evox-*.tar' -D "$T/unduh" || { err "Unduhan gagal"; exit 1; }
    F=$(ls "$T/unduh"/gapps-evox-*.tar 2>/dev/null | head -n1)
    [ -n "$F" ] && utuh "$F" || { err "Berkasnya tidak utuh, source tidak diubah"; exit 1; }
    (umask 022; tar -C "$SRC" --no-overwrite-dir --exclude='*.xml' -xf "$F") || { err "Gagal menulis ke $SRC"; exit 1; }
    (cd "$SRC" && sha256sum -c --quiet gapps-evox.sha256) || { err "Isi $SRC/vendor/gms tidak cocok"; exit 1; }
    ok "SELESAI: $(wc -l < "$SRC/gapps-evox.sha256") berkas GApps terpasang di $SRC/vendor/gms"
    exit 0
fi

# ------------------------------------------------- simpan ke GitHub Release
F=$(terbaru)
[ -n "$F" ] || { err "Belum ada cadangan GApps di $OUT. Jalankan cadangan-gapps.sh dulu."; exit 1; }
NAMA=$(basename "$F"); TAG=${NAMA%.tar}; TAG=${TAG#gapps-evox-}
info "Memeriksa $NAMA"
utuh "$F" || { err "$F tidak utuh. Jalankan lagi cadangan-gapps.sh."; exit 1; }
rm -rf "$T/uji"
S=$(sha "$F"); B=$(stat -c %s "$F")
ok "Utuh, $(du -h "$F" | cut -f1)"
login

cocok() {   # yang tersimpan di GitHub sama dengan yang di server
    local b d
    IFS=$'\t' read -r b d <<<"$(tersimpan "$TAG" "$NAMA")"
    [ "$b" = "$B" ] || return 1
    [ -z "$d" ] || [ "$d" = "sha256:$S" ]
}
if ! "$GH" repo view "$REPO" --json name >/dev/null 2>&1; then
    info "Membuat repo private $REPO"
    "$GH" repo create "$REPO" --private --add-readme -d "Cadangan berkas besar GApps EvoX (vendor/gms)" >/dev/null || { err "Repo gagal dibuat"; exit 1; }
    sleep "${JEDA:-5}"
fi
V=$("$GH" repo view "$REPO" --json visibility --jq .visibility 2>/dev/null)
[ "$V" = PRIVATE ] || { err "Repo $REPO tidak private ($V). Berhenti, tidak ada yang diupload."; exit 1; }

if cocok; then ok "Berkas ini sudah tersimpan, tidak diupload lagi"; else
    "$GH" release view "$TAG" -R "$REPO" >/dev/null 2>&1 || \
        "$GH" release create "$TAG" -R "$REPO" --title "GApps EvoX $TAG" \
            --notes "Isi berkas LFS vendor/gms commit $TAG. Memulihkan: termius/gapps-link.sh pulihkan" >/dev/null || { err "Release gagal dibuat"; exit 1; }
    info "Upload ke GitHub, tunggu sampai selesai"
    for coba in 1 2 3; do
        "$GH" release upload "$TAG" "$F" -R "$REPO" --clobber && cocok && break
        [ "$coba" = 3 ] && { err "Upload gagal. Jalankan lagi skrip ini."; exit 1; }
        info "Upload terputus, coba lagi"; sleep "${JEDA:-5}"
    done
fi
echo
ok "SELESAI, tersimpan utuh di GitHub:"
echo "https://github.com/$REPO/releases/tag/$TAG"
echo "Repo-nya private: link hanya terbuka kalau kamu login GitHub."
