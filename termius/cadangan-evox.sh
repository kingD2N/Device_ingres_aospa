#!/bin/bash
# Cadangkan source EvoX (branch cnb) ke GitHub sendiri, dengan cara fork.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/cadangan-evox.sh)
#
# Yang difork hanya repo milik Evolution-X (sekitar 75). Sisanya, sekitar 1.200 repo, milik Google (AOSP),
# LineageOS, dan lainnya, jadi tidak ikut hilang kalau EvoX dihapus. Fork tetap ada walau repo asalnya
# dihapus, tidak memakan ruang di server, dan tetap ada setelah sewa server habis.
#
# Login GitHub memakai kode di browser HP. Tokennya hanya disimpan di folder sementara dan dihapus saat
# skrip selesai atau dihentikan. Aman diulang: yang sudah difork dilewati.
#
#   ORG=nama           organisasi GitHub tujuan (bila kosong, ditanyakan)
#   EVOX_BRANCH=cnb    branch yang dicadangkan
#   cek                hanya periksa cadangan yang sudah ada, tanpa login:  ORG=nama bash ... cek
set -uo pipefail

ASAL=Evolution-X
BR=${EVOX_BRANCH:-cnb}
JEDA=${JEDA:-3}
info() { printf '\033[1;34m[..]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[!!]\033[0m %s\n' "$*" >&2; }

umask 077
T=$(mktemp -d) || exit 1
export GH_CONFIG_DIR="$T/gh" GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_TERMINAL_PROMPT=0 GH_NO_UPDATE_NOTIFIER=1
export GH_BROWSER=true   # server tidak punya browser; tanpa ini gh membuka lynx dan menutupi kode login
unset GH_TOKEN GITHUB_TOKEN GH_PROMPT_DISABLED
beres() { [ -n "${GH:-}" ] && "$GH" auth logout --hostname github.com >/dev/null 2>&1; rm -rf "$T"; }
trap beres EXIT
trap 'exit 130' INT TERM

# SHA branch di sebuah repo; kosong bila repo atau branch-nya tidak ada.
sha() { git ls-remote "https://github.com/$1" "refs/heads/$2" 2>/dev/null | cut -c1-40; }

daftar() {
    git clone -q --depth 1 -b "$BR" "https://github.com/$ASAL/manifest" "$T/manifest" || return 1
    python3 - "$T/manifest" "$ASAL" "$BR" <<'PY'
import os, sys, xml.etree.ElementTree as X
top, asal = sys.argv[1], sys.argv[2].lower()
rem, proj, dflt = {}, [], [None, None]
def baca(f):
    for e in X.parse(os.path.join(top, f)).getroot():
        if e.tag == "remote": rem[e.get("name")] = (e.get("fetch"), e.get("revision"))
        elif e.tag == "default": dflt[:] = [e.get("remote"), e.get("revision")]
        elif e.tag == "include": baca(e.get("name"))
        elif e.tag == "project": proj.append((e.get("name"), e.get("remote"), e.get("revision")))
baca("default.xml")
hasil = {("manifest", sys.argv[3])}
for n, r, v in proj:
    fetch, rev = rem.get(r or dflt[0]) or ("", None)
    v = (v or rev or dflt[1] or "").replace("refs/heads/", "")
    u = (fetch.rstrip("/") + "/" + n).lower()
    if ("github.com/" + asal + "/") in u or n.lower().startswith(asal + "/"): hasil.add((n.split("/")[-1], v))
for n, v in sorted(hasil): print(n, v)
PY
}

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

# Bandingkan cadangan dengan aslinya, per branch yang dipakai manifest (sebagian repo Qualcomm punya
# nama branch sendiri). Hasil: $sama, $beda (daftar), $kurang (daftar).
periksa() {
    local r v a b
    sama=0; beda=(); kurang=()
    while read -r r v; do
        b=$(sha "$ORG/$r" "$v")
        if [ -z "$b" ]; then kurang+=("$r:$v"); continue; fi
        a=$(sha "$ASAL/$r" "$v")
        if [ -z "$a" ] || [ "$a" = "$b" ]; then sama=$((sama + 1)); else beda+=("$r:$v"); fi
    done < "$T/daftar"
}
ada() { git ls-remote --heads "https://github.com/$ORG/$1" 2>/dev/null | grep -q refs/heads/; }

mode=${1:-fork}
ORG=${ORG:-}
if [ -z "$ORG" ]; then
    cat <<X

Cadangannya sekitar 75 repo, jadi lebih rapi di organisasi sendiri (gratis), tidak bercampur dengan
repo kamu yang lain.

  1. Buka di browser HP:  https://github.com/account/organizations/new?plan=free
  2. Isi nama organisasi (bebas), pilih "My personal account", lalu selesaikan.

X
    read -rp "Ketik nama organisasinya di sini: " ORG </dev/tty
fi
[[ "$ORG" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]] || { err "Nama organisasi tidak sah: '$ORG'"; exit 1; }

info "Membaca daftar repo EvoX ($BR)"
daftar > "$T/daftar"
mapfile -t REPO < <(cut -d' ' -f1 "$T/daftar" | sort -u)
JML=$(wc -l < "$T/daftar")
[ "${#REPO[@]}" -ge 10 ] || { err "Daftar repo gagal dibaca (${#REPO[@]} repo). Cek internet server."; exit 1; }
ok "${#REPO[@]} repo milik $ASAL, $JML branch dipakai"

if [ "$mode" = cek ]; then
    periksa
    ok "Tersimpan dan sama dengan aslinya: $sama dari $JML branch"
    [ "${#beda[@]}" = 0 ] || info "Aslinya sudah lebih baru: ${beda[*]}"
    [ "${#kurang[@]}" = 0 ] || { err "Belum ada di $ORG: ${kurang[*]}"; exit 1; }
    exit 0
fi

siapkan_gh || { err "gh gagal diunduh"; exit 1; }
info "Login GitHub: salin kode yang muncul, tekan Enter, lalu buka https://github.com/login/device di browser HP"
"$GH" auth login --hostname github.com --git-protocol https --web --scopes read:org </dev/tty || { err "Login gagal"; exit 1; }
"$GH" api "orgs/$ORG" --jq .login >/dev/null 2>"$T/e" || { err "Organisasi $ORG tidak ditemukan: $(head -n1 "$T/e")"; exit 1; }

n=0; gagal=0
for r in "${REPO[@]}"; do
    n=$((n + 1))
    if ada "$r"; then printf '  %3d/%d  sudah ada  %s\n' "$n" "${#REPO[@]}" "$r"; continue; fi
    for coba in 1 2 3; do
        if "$GH" api -X POST "repos/$ASAL/$r/forks" -f "organization=$ORG" -F default_branch_only=false --jq .full_name >"$T/o" 2>"$T/e"; then
            printf '  %3d/%d  fork       %s\n' "$n" "${#REPO[@]}" "$(cat "$T/o")"; coba=0; break
        fi
        grep -qiE 'rate limit|abuse|HTTP (403|429|5..)' "$T/e" || break
        grep -qi 'access restrictions' "$T/e" && break
        info "GitHub minta jeda, tunggu $((coba * JEDA * 20)) detik"; sleep $((coba * JEDA * 20))
    done
    if [ "$coba" != 0 ]; then
        err "$r: $(head -n1 "$T/e")"; gagal=$((gagal + 1))
        [ "$gagal" -ge 3 ] && { err "Berhenti dulu, 3 repo gagal. Kirim screenshot layar ini."; exit 1; }
    fi
    sleep "$JEDA"
done

info "Memeriksa hasilnya (GitHub menyalin di belakang layar, bisa beberapa menit)"
for _ in 1 2 3 4 5 6; do
    periksa; [ "${#kurang[@]}" = 0 ] && break
    sleep $((JEDA * 10))
done
echo
if [ "${#kurang[@]}" = 0 ]; then
    ok "SELESAI: ${#REPO[@]} repo EvoX tersimpan di https://github.com/$ORG ($sama dari $JML branch sama persis dengan aslinya)"
    [ "${#beda[@]}" = 0 ] || info "Aslinya berubah selama proses: ${beda[*]}"
else
    err "Belum lengkap, ${#kurang[@]} branch: ${kurang[*]}"; err "Jalankan perintah yang sama sekali lagi, yang sudah ada dilewati."; exit 1
fi
