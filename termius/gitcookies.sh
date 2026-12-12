#!/usr/bin/env bash
# Simpan cookie git googlesource (android.googlesource.com) di akun server ini supaya
# repo sync dari AOSP tidak kena batas kuota (429 / RESOURCE_EXHAUSTED).
#
# Pakai:
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/gitcookies.sh)
#   bash <(curl -fsSL .../gitcookies.sh) hapus     # hapus cookie googlesource dari akun ini
#
# Skrip ini tidak berisi cookie. Cookie ditempel saat diminta (tidak tampil di layar dan
# tidak masuk riwayat terminal), lalu hanya disimpan di ~/.gitcookies (izin 600).
set -u

# [cd-home] Mulai selalu dari folder home: folder terminal saat ini bisa saja sudah
# dihapus (mis. ~/evox setelah bersih).
cd "$HOME" 2>/dev/null || cd /

info() { echo -e "\033[1;34m[..]\033[0m $*"; }
ok()   { echo -e "\033[1;32m[OK]\033[0m $*"; }
err()  { echo -e "\033[1;31m[GAGAL]\033[0m $*" >&2; }

command -v git >/dev/null || { err "git tidak ada"; exit 1; }
COOK="$HOME/.gitcookies"
HOSTS="android.googlesource.com android-review.googlesource.com"
umask 077

# Tulis ulang ~/.gitcookies tanpa baris milik host googlesource di atas (baris lain tetap).
strip_hosts() {
    local tmp
    tmp=$(mktemp "$HOME/.gitcookies.XXXXXX") || return 1
    if [ -f "$COOK" ]; then
        awk -F'\t' -v hosts=" $HOSTS " 'index(hosts, " " $1 " ") == 0' "$COOK" > "$tmp"
    fi
    mv -f "$tmp" "$COOK" && chmod 600 "$COOK"
}

if [ "${1:-}" = "hapus" ]; then
    strip_hosts || { err "Gagal menulis $COOK"; exit 1; }
    [ -s "$COOK" ] || rm -f "$COOK"
    ok "Cookie googlesource dihapus dari akun ini"
    exit 0
fi

echo "Buka https://www.googlesource.com/new-password lalu login dengan akun Google."
echo "Dari baris android.googlesource.com, salin bagian setelah 'o,' (berawalan git-...=1//...)."
echo "Boleh juga menempel satu baris utuh itu, atau seluruh skrip dari halaman Google; skrip mengambil bagian cookie-nya sendiri."
echo "Tempel di bawah (tidak tampil di layar), lalu Enter."
printf 'Cookie: '
IFS= read -rs COOKIE
# Kalau yang ditempel skrip utuh dari halaman Google (beberapa baris), ambil baris yang berisi
# git-...=... dan habiskan sisa tempelan supaya tidak ikut dijalankan terminal.
while IFS= read -rs -t 1 more; do
    case "$COOKIE" in *git-*=*) ;; *) COOKIE="$more" ;; esac
done
unset more
echo
COOKIE="${COOKIE//$'\r'/}"
# baris utuh (dipisah koma atau tab): ambil kolom terakhir
case "$COOKIE" in
    *,*) COOKIE="${COOKIE##*,}" ;;
esac
case "$COOKIE" in
    *$'\t'*) COOKIE="${COOKIE##*$'\t'}" ;;
esac
COOKIE="${COOKIE//[[:space:]]/}"
if ! [[ "$COOKIE" =~ ^git-[^=]+=.+$ ]]; then
    unset COOKIE
    err "Format cookie tidak dikenal (harus berawalan git-...=...)"
    exit 1
fi

strip_hosts || { unset COOKIE; err "Gagal menulis $COOK"; exit 1; }
for h in $HOSTS; do
    printf '%s\tFALSE\t/\tTRUE\t2147483647\to\t%s\n' "$h" "$COOKIE" >> "$COOK"
done
unset COOKIE
chmod 600 "$COOK"

cur=$(git config --global --get http.cookiefile 2>/dev/null || true)
if [ "$cur" != "$COOK" ]; then
    git config --global http.cookiefile "$COOK"
    if [ -n "$cur" ]; then info "http.cookiefile diganti: $cur -> $COOK"
    else info "http.cookiefile = $COOK"; fi
fi

info "Tes akses googlesource (jalur /a/ hanya bisa dengan cookie yang sah)..."
if GIT_TERMINAL_PROMPT=0 git ls-remote https://android.googlesource.com/a/platform/manifest HEAD 2>/dev/null | grep -q HEAD; then
    ok "Cookie bekerja. Sekarang jalankan sync lagi dari menu (perintah 4)."
else
    err "Tes gagal (cookie salah, kedaluwarsa, atau sudah dicabut)."
    echo "Buat cookie baru lalu jalankan lagi. Hapus dengan: bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/gitcookies.sh) hapus"
    exit 1
fi
