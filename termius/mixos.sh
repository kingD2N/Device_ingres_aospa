#!/bin/bash
# Build MIX OS (ROM kingD2N, dasar LineageOS 24 / Android 17) untuk POCO F4 GT (ingres).
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/mixos.sh)          # sync + build
#   ... mixos.sh) build | sync | status | upload | clean      # sama seperti ROM lain
#   ... mixos.sh) akses                                       # hanya menyiapkan akses ke repo private
#   ... mixos.sh) telegram                                    # pasang bot Telegram sendiri: hasil build dikirim dengan gambar MIX OS
#   ... mixos.sh) telegram kirim [--ulang]                    # kirim hasil build terakhir sekarang; telegram hapus = lupakan bot
#   ... mixos.sh) siap                                        # akses + ambil repo terbaru, tanpa build (dipakai rom-menu.sh)
#
# Bagian khusus MIX OS ada di repo private kingD2N/MIX-OS. Server ini mendapat kunci sendiri yang hanya bisa
# MEMBACA repo itu (deploy key). Kuncinya didaftarkan sekali lewat login GitHub dengan kode; token loginnya
# dihapus lagi setelah itu. Mencabut akses server: github.com/kingD2N/MIX-OS/settings/keys
#
#   SRC=~/mixos   VARIANT=user   GAPPS=1   dan pengaturan lain sama dengan build-ingres.sh (LineageOS 24)
set -uo pipefail
cd ~ || exit 1

REPO=${REPO:-kingD2N/MIX-OS}
export MIXOS_DIR="${MIXOS_DIR:-$HOME/.mixos}" SRC="${SRC:-$HOME/mixos}"
KUNCI="$HOME/.ssh/mixos_baca"
DASAR=${DASAR:-https://raw.githubusercontent.com/kingD2N/android_device_xiaomi_ingres-old/lineage-24.0/build-ingres.sh}
SKRIP="$HOME/build-mixos.sh"
AKSI=${1:-}
info() { printf '\033[1;34m[..]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[!!]\033[0m %s\n' "$*" >&2; }
case "$AKSI" in ""|build|sync|status|upload|clean|akses|siap|telegram) ;; *) err "Perintah tidak dikenal: $AKSI"; exit 1 ;; esac

T=$(mktemp -d) || exit 1; chmod 700 "$T"
beres() { [ -n "${GH:-}" ] && GH_CONFIG_DIR="$T/gh" "$GH" auth logout --hostname github.com >/dev/null 2>&1; rm -rf "$T"; }
trap beres EXIT
trap 'exit 130' INT TERM

# ------------------------------------------------- akses repo private
# Lewat ssh.github.com port 443; kunci server GitHub diambil dari api.github.com/meta (https), bukan dipercaya buta.
kenali_github() {
    mkdir -p ~/.ssh && chmod 700 ~/.ssh
    [ -s ~/.ssh/mixos_known ] && return 0
    curl -fsSL https://api.github.com/meta | python3 -c 'import json,sys
for k in json.load(sys.stdin)["ssh_keys"]: print("[ssh.github.com]:443", k)' > "$T/kh" 2>/dev/null
    [ -s "$T/kh" ] && mv "$T/kh" ~/.ssh/mixos_known
}
rgit() { GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -i $KUNCI -o IdentitiesOnly=yes -o BatchMode=yes -o UserKnownHostsFile=$HOME/.ssh/mixos_known -o StrictHostKeyChecking=yes" git "$@"; }
URL=${URL:-ssh://git@ssh.github.com:443/$REPO.git}
bisa_baca() { [ -s "$KUNCI" ] && rgit ls-remote -q "$URL" HEAD >/dev/null 2>&1; }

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
siapkan_akses() {
    info "Server ini belum punya akses ke $REPO"
    [ -s "$KUNCI" ] && [ -s "$KUNCI.pub" ] || { rm -f "$KUNCI" "$KUNCI.pub"; ssh-keygen -q -t ed25519 -N '' -C "mixos-$(hostname)" -f "$KUNCI" || return 1; }
    siapkan_gh || { err "gh gagal diunduh"; return 1; }
    info "Login GitHub: salin kode yang muncul, tekan Enter, lalu buka https://github.com/login/device di browser HP"
    (   # token hanya hidup di folder sementara
        export GH_CONFIG_DIR="$T/gh" GIT_CONFIG_GLOBAL="$T/gitconfig" GH_BROWSER=true GH_NO_UPDATE_NOTIFIER=1
        unset GH_TOKEN GITHUB_TOKEN GH_PROMPT_DISABLED
        "$GH" auth login --hostname github.com --git-protocol https --web <"${TTY:-/dev/tty}" || exit 1
        "$GH" repo deploy-key add "$KUNCI.pub" -R "$REPO" -t "server $(hostname) $(date +%Y-%m-%d)"
    ) || { err "Kunci server gagal didaftarkan ke $REPO"; return 1; }
    GH_CONFIG_DIR="$T/gh" "$GH" auth logout --hostname github.com >/dev/null 2>&1
    sleep "${JEDA:-3}"
}

if [ "$AKSI" = status ]; then
    [ -f "$MIXOS_DIR/mixos.sh" ] || { info "MIX OS belum pernah dibuild di server ini"; exit 0; }
else
    command -v ssh >/dev/null && command -v ssh-keygen >/dev/null || { err "ssh tidak ada di server ini"; exit 1; }
    kenali_github || { err "Tidak bisa mengambil kunci server GitHub"; exit 1; }
    bisa_baca || siapkan_akses || exit 1
    bisa_baca || { err "Repo $REPO belum bisa dibaca. Kirim screenshot layar ini."; exit 1; }
    ok "Akses baca ke $REPO siap"
    [ "$AKSI" = akses ] && exit 0
fi

# ------------------------------------------------- satu build per akun
if [ -z "$AKSI" ] || [ "$AKSI" = build ] || [ "$AKSI" = sync ]; then
    lain=$(for p in $(pgrep -u "$(id -u)" -f '^bash [^ ]*build[-_][A-Za-z0-9_-]+\.sh( |$)'); do
        a=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null) || continue
        case "$a" in *build-status.sh*|*".sh status"*|*".sh upload"*|"") continue ;; esac
        a=${a#bash }; a=${a%% *}; echo "${a##*/}"
    done | sort -u | tr '\n' ' ')
    [ -z "$lain" ] || { err "Masih ada build yang jalan di akun ini: $lain- tunggu selesai dulu (server: satu build per akun)."; exit 1; }
    [ -n "${TMUX:-}${STY:-}" ] || { err "Ketik byobu dulu, tekan Enter, lalu jalankan perintah ini lagi. Tanpa byobu, build berhenti saat Termius ditutup."; exit 1; }
fi

# ------------------------------------------------- ambil versi terbaru lalu jalankan
if [ "$AKSI" != status ]; then
    if [ -d "$MIXOS_DIR/.git" ]; then
        rgit -C "$MIXOS_DIR" fetch -q --depth 1 "$URL" HEAD && git -C "$MIXOS_DIR" reset -q --hard FETCH_HEAD && git -C "$MIXOS_DIR" clean -qfd || { err "Gagal memperbarui $MIXOS_DIR"; exit 1; }
    else
        rm -rf "$MIXOS_DIR"; rgit clone -q --depth 1 "$URL" "$MIXOS_DIR" || { err "Gagal mengambil $REPO"; exit 1; }
        chmod 700 "$MIXOS_DIR"
    fi
    ok "MIX OS $(git -C "$MIXOS_DIR" log -1 --format='%h %s')"
fi
if [ "$AKSI" = telegram ]; then
    trap - EXIT; beres
    HASIL_DIR="${HASIL_DIR:-$HOME/hasil-mixos}" exec python3 -I "$MIXOS_DIR/telegram.py" "${2:-pasang}" "${@:3}"
fi
if [ "$AKSI" = siap ]; then echo; cat "$MIXOS_DIR/media/logo-server.ansi" 2>/dev/null; echo; exit 0; fi
curl -fsSL -o "$T/skrip" "$DASAR" && bash -n "$T/skrip" && grep -q MIXOS_DIR "$T/skrip" || { err "Gagal mengunduh skrip build LineageOS 24"; exit 1; }
mv -f "$T/skrip" "$SKRIP"
trap - EXIT; beres
exec bash "$SKRIP" ${AKSI:+"$AKSI"}
