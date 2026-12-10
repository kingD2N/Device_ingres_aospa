#!/usr/bin/env bash
# Setup server / folder home baru untuk build ROM ingres (POCO F4 GT), satu perintah:
#   1) token GitHub (tanpa token, sync ditolak GitHub dengan error 403)
#   2) kunci tanda tangan kingD2N (dipulihkan dari backup .tgz di folder home)
#   3) cookie googlesource (opsional)
#   4) buka menu ROM
#
# Pakai:
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/setup-server.sh)
#   bash <(curl -fsSL .../setup-server.sh) evox66    # setelah setup langsung ke menu ROM itu
#
# Skrip ini tidak berisi token, cookie, atau kunci. Langkah yang sudah beres dilewati otomatis,
# jadi aman dijalankan berulang kali.
set -u

# [cd-home] Mulai selalu dari folder home: folder terminal saat ini bisa saja sudah dihapus.
cd "$HOME" 2>/dev/null || cd /

T="${SETUP_RAW:-https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius}"
KEYS_DIR="${KEYS_DIR:-$HOME/.ingres-keys}"

c_ok=$'\e[1;32m'; c_in=$'\e[1;34m'; c_wr=$'\e[1;33m'; c_er=$'\e[1;31m'; c_0=$'\e[0m'
ok()   { echo "${c_ok}[OK]${c_0} $*"; }
info() { echo "${c_in}[..]${c_0} $*"; }
warn() { echo "${c_wr}[!!]${c_0} $*"; }
err()  { echo "${c_er}[GAGAL]${c_0} $*" >&2; }
step() { echo; echo "${c_in}== $* ==${c_0}"; }

# Jalankan skrip lain dari folder termius kingD2N (unduh dulu supaya gagal unduh ketahuan).
run_remote() {
    local n=$1 u s
    shift
    u="$T/$n"
    case "$u" in http*) u="$u?$(date +%s)" ;; esac
    s=$(curl -fsSL "$u") && [ -n "$s" ] || { err "Gagal mengunduh $n"; return 1; }
    bash <(printf '%s\n' "$s") "$@"
}

ask_yes() {   # $1 = pertanyaan; jawaban default: tidak
    local a
    read -rp "$1 [y/N] " a
    case "$a" in y|Y|ya|YA|Ya) return 0 ;; *) return 1 ;; esac
}

for t in git curl; do
    command -v "$t" >/dev/null || { err "$t tidak ada di server"; exit 1; }
done

echo "${c_in}Setup server build ROM ingres (kingD2N)${c_0}"
echo "   Akun   : $(id -un)@$(hostname 2>/dev/null)"
echo "   Home   : $HOME  (folder ini juga tujuan upload SFTP)"
echo "   Disk   : $(df -h --output=avail "$HOME" 2>/dev/null | tail -n 1 | tr -d ' ') kosong"
command -v repo >/dev/null || warn "Perintah repo tidak ada di server; sync ROM butuh repo."

# ---------------------------------------------------------------- 1) token GitHub
step "1/4 Token GitHub"
has_cred() {
    grep -q '@github\.com' "$HOME/.git-credentials" 2>/dev/null \
        && git config --global --get-all credential.helper 2>/dev/null | grep -qx store
}
gh_ok() {
    GIT_TERMINAL_PROMPT=0 timeout 60 git ls-remote https://github.com/kingD2N/Device_ingres_aospa HEAD >/dev/null 2>&1
}
if has_cred && gh_ok; then
    ok "Token GitHub sudah ada dan bekerja"
else
    info "Token GitHub belum ada di akun ini."
    echo "   Buat di https://github.com/settings/personal-access-tokens/new"
    echo "   (nama bebas, Repository access: Public repositories, tanpa izin lain), salin tokennya."
    run_remote github-token.sh || { err "Token belum terpasang. Ulangi perintah setup ini setelah token siap."; exit 1; }
fi

# ---------------------------------------------------------------- 2) kunci tanda tangan
step "2/4 Kunci tanda tangan kingD2N"
KEYS_MISSING=0
nkeys=$(find "$KEYS_DIR" -maxdepth 1 -name '*.pk8' 2>/dev/null | wc -l)
if [ "$nkeys" -gt 0 ]; then
    ok "Kunci tanda tangan ada ($nkeys kunci di $KEYS_DIR)"
else
    b=$(ls -1t "$HOME"/ingres-keys-backup*.tgz "$HOME"/*keys*.tgz 2>/dev/null | head -n 1)
    if [ -n "$b" ]; then
        info "Kunci belum ada, backup ditemukan: $b"
        run_remote server-tools.sh pulihkan || true
    fi
    nkeys=$(find "$KEYS_DIR" -maxdepth 1 -name '*.pk8' 2>/dev/null | wc -l)
    if [ "$nkeys" -gt 0 ]; then
        ok "Kunci tanda tangan siap ($nkeys kunci)"
    else
        KEYS_MISSING=1
        warn "Kunci tanda tangan BELUM ada di akun ini."
        echo "   Upload file ingres-keys-backup-*.tgz lewat SFTP Termius ke folder:"
        echo "     $HOME"
        echo "   lalu jalankan perintah setup ini lagi."
        echo "   Tanpa kunci: sync boleh, tapi JANGAN build. Build akan membuat kunci baru, dan ROM-nya"
        echo "   tidak bisa di-flash di atas ROM lama tanpa format data."
        ask_yes "Lanjut ke menu ROM untuk sync saja?" || { echo "Berhenti. Upload backup kunci dulu."; exit 0; }
    fi
fi

# ---------------------------------------------------------------- 3) cookie googlesource
step "3/4 Cookie googlesource (opsional)"
if grep -q '^android\.googlesource\.com' "$HOME/.gitcookies" 2>/dev/null; then
    ok "Cookie googlesource sudah ada"
else
    info "Belum ada. Wajib untuk build OrangeFox; untuk ROM hanya perlu kalau sync AOSP kena batas kuota (429)."
    if ask_yes "Pasang cookie googlesource sekarang?"; then
        run_remote gitcookies.sh || warn "Cookie belum terpasang; sync tetap bisa jalan tanpa cookie."
    else
        info "Dilewati"
    fi
fi

# ---------------------------------------------------------------- 4) menu ROM
step "4/4 Menu ROM"
if [ "$KEYS_MISSING" = 1 ]; then
    warn "Ingat: kunci belum ada. Pilih sync saja (perintah 4), jangan build."
fi
ok "Setup selesai. Membuka menu ROM..."
run_remote rom-menu.sh "$@"
