#!/usr/bin/env bash
# Alat build (build/soong) di source ROM berubah sendiri sehingga build gagal, mis.
#   build/soong/java/aapt2.go: "android/soong/remoteexec" imported and not used
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/soong-cek.sh) [folder source]
#
# 1. Menunjukkan apa yang berubah dibanding source resmi dan kemungkinan asalnya.
# 2. Mengembalikan java/aapt2.go saja. Perubahannya disimpan dulu di ~/soong-berubah.diff.
# Nilai variabel server tidak ditampilkan, hanya namanya.
set -uo pipefail
SRC="${1:-$HOME/mixos}"; D="$SRC/build/soong"; F=java/aapt2.go; SIMPAN="$HOME/soong-berubah.diff"
ok()   { echo -e "\033[1;32m[OK]\033[0m $*"; }
info() { echo -e "\033[1;34m[..]\033[0m $*"; }
err()  { echo -e "\033[1;31m[GAGAL]\033[0m $*" >&2; }
cd "$D" 2>/dev/null && git rev-parse -q --verify HEAD >/dev/null 2>&1 || { err "Tidak ada $D"; exit 1; }

echo "== build/soong di $(basename "$SRC") =="
url=$(git config --get-regexp '^remote\..*\.url$' 2>/dev/null | awk 'NR==1 {print $2}')
echo "commit: $(git log -1 --format='%h %cd %s' --date=short | cut -c1-90)"
echo "asal  : ${url:-?}"
ubah=$(git status --short 2>/dev/null)
if [ -z "$ubah" ]; then echo "berubah: tidak ada"; else echo "berubah: $(wc -l <<<"$ubah") berkas"; head -n 12 <<<"$ubah"; fi
echo "-- perubahan $F"
git diff -- "$F" | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' | cut -c1-110 | head -n 24
echo "waktu berubah: $(stat -c '%y' "$F" | cut -d. -f1) | source diambil: $(stat -c '%y' Android.bp | cut -d. -f1) | sekarang: $(date '+%F %T')"

echo "-- kemungkinan asal"
echo "variabel: $(compgen -e | grep -E 'RBE|REMOTE|REWRAPPER|SOONG|HIVE|ROM_|^ROM|BUILD|NINJA|NOTIF|BASH_ENV|PRELOAD' | sort | tr '\n' ' ')"
echo "repo    : $(type -a repo 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')"
echo "hook git: $(git config --get core.hooksPath || echo '-') | $(git config --get init.templateDir || echo '-')"
for h in "$(git rev-parse --git-path hooks)"/*; do
    [ -f "$h" ] && [ -x "$h" ] && case "$h" in *.sample) ;; *) echo "          $(basename "$h")" ;; esac
done
grep -IlsE 'aapt2\.go|remoteexec' "$HOME"/.bashrc "$HOME"/.profile "$HOME"/.bash_aliases "$HOME"/bin/* "$HOME"/*.sh /etc/profile.d/* /usr/local/bin/* 2>/dev/null \
    | grep -v soong-cek | head -n 8 | sed 's/^/menyebut aapt2.go: /'
grep -rIlsE 'soong/java/aapt2\.go|java/aapt2\.go' "$SRC"/vendor/*/build "$SRC"/vendor/*/*.sh "$SRC"/device/xiaomi --include='*.sh' --include='*.py' --include='*.patch' 2>/dev/null \
    | head -n 8 | sed 's/^/menyebut aapt2.go: /'

# Bot server menampilkan nama ROM dari sini (dicari supaya MIX OS bisa tampil dengan namanya sendiri).
echo "-- nama ROM untuk bot server"
echo "manifest: $(git -C "$SRC/.repo/manifests" config remote.origin.url 2>/dev/null | sed 's#.*github.com[/:]##')"
for b in m mka soong_ui ninja python3 bash; do type -a "$b" 2>/dev/null; done | awk '{print $NF}' | grep -vE '^(/usr)?/s?bin/|^function$' | sort -u | head -n 6 | sed 's/^/perintah: /'
{ [ -n "${BASH_ENV:-}" ] && echo "BASH_ENV: $BASH_ENV"; [ -n "${LD_PRELOAD:-}" ] && echo "LD_PRELOAD: $LD_PRELOAD"; }
grep -IlsiE 'serverhive|build (failed|completed)|manifests' /etc/profile.d/* /etc/bash.bashrc /usr/local/bin/* "$HOME"/.bashrc "$HOME"/.profile 2>/dev/null | head -n 8 | sed 's/^/skrip   : /'

echo "-- perbaikan"
if git diff --quiet -- "$F"; then
    if grep -q '"android/soong/remoteexec"' "$F"; then
        err "$F memang begitu di commit ini, tidak diubah. Kirim screenshot layar ini."
    else
        ok "$F sudah sama dengan source resmi."
    fi
else
    git diff >"$SIMPAN" && git checkout -q -- "$F" && git diff --quiet -- "$F" \
        && ok "$F dikembalikan ke source resmi (perubahan lama disimpan di $SIMPAN)" \
        || err "$F tidak bisa dikembalikan. Kirim screenshot layar ini."
fi
