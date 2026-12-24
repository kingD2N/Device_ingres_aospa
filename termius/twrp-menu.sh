#!/usr/bin/env bash
#
# Build TWRP (Recovery Project™) untuk ingres (POCO F4 GT) di server lewat Termius.
# Isi sama dengan workflow GitHub kingD2N/TWRP-PROJECT- ("Recovery Build"):
#   manifest minimal TWRP (twrp-12.1) + device tree kingD2N/device_xiaomi_ingres-TWRP (main),
#   nama "Team Win Recovery Project" diganti "Recovery Project™",
#   lunch twrp_ingres-eng, mka adbd recoveryimage.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/twrp-menu.sh)
#
#   ... twrp-menu.sh build     # build (source dipakai lagi kalau sudah ada)
#   ... twrp-menu.sh sync      # sync ulang source TWRP lalu build
#   ... twrp-menu.sh status    # progres build
#   ... twrp-menu.sh upload    # upload ulang hasil terakhir ke GoFile
#   ... twrp-menu.sh stop      # hentikan build
#   ... twrp-menu.sh bersih    # hapus source TWRP (hemat disk)
#
# Pengaturan (tulis di depan perintah): MANIFEST_BRANCH=twrp-12.1  TREE_BRANCH=main  GOFILE=0
# Build jalan di sesi byobu 'twrp' (aman kalau Termius ditutup), log ~/build-twrp.log,
# hasil di ~/hasil-twrp/<tanggal>/ lalu diupload ke GoFile.

set -uo pipefail

# [cd-home] Mulai selalu dari folder home: folder terminal saat ini bisa saja sudah
# dihapus (mis. ~/evox setelah bersih), dan git/repo gagal "Unable to read current
# working directory" kalau dijalankan dari folder yang sudah tidak ada.
cd "$HOME" 2>/dev/null || cd /

RAW=https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius
MANIFEST_URL=https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git
MANIFEST_BRANCH="${MANIFEST_BRANCH:-twrp-12.1}"
TREE_URL=https://github.com/kingD2N/device_xiaomi_ingres-TWRP
TREE_BRANCH="${TREE_BRANCH:-main}"
DEVICE_PATH=device/xiaomi/ingres
PRODUCT=twrp_ingres
WORK="$HOME/twrp-ingres"
SRC="$WORK/$MANIFEST_BRANCH"
HASIL="$HOME/hasil-twrp"
LOG="$HOME/build-twrp.log"
SELF="$HOME/.cache/twrp-ingres/twrp-menu.sh"
SESSION=twrp

c_ok=$'\e[1;32m'; c_in=$'\e[1;34m'; c_wr=$'\e[1;33m'; c_er=$'\e[1;31m'; c_0=$'\e[0m'
ok()   { echo "${c_ok}[OK]${c_0} $*"; }
info() { echo "${c_in}[..]${c_0} $*"; }
warn() { echo "${c_wr}[!!]${c_0} $*"; }
err()  { echo "${c_er}[GAGAL]${c_0} $*" >&2; }

# repo: /usr/bin/repo di server versi lama dan tidak bisa diperbarui (bukan milik akun ini), jadi
# muncul "A new version of repo ... The launcher is not writable". Pakai launcher terbaru dari
# .repo/repo/repo (disalin ke ~/bin/repo); bila belum ada, repo bawaan server.
repo() {
    local l="$HOME/bin/repo" n="./.repo/repo/repo"
    if [ -f "$n" ] && ! cmp -s "$n" "$l" 2>/dev/null; then
        mkdir -p "$HOME/bin" && cp -f "$n" "$l" && chmod +x "$l"
    fi
    if [ -x "$l" ]; then "$l" "$@"; else command repo "$@"; fi
}
die()  { err "$*"; exit 1; }
STRIP='s/\x1b\[[0-9;?]*[a-zA-Z]//g'

# ---------------------------------------------------------------- sesi latar
# Sesi build dibuat langsung dengan tmux (kalau terpasang) atau screen. byobu di server bisa
# memakai backend screen; perintah gaya tmux ("byobu new-session -d -s ...") di screen tidak
# membuat sesi apa pun, jadi build tidak pernah jalan walau menu bilang "berjalan".
sesi_siapkan() {
    [ -n "${SESI_BE:-}" ] && return 0
    if command -v tmux >/dev/null 2>&1; then SESI_BE=tmux; return 0; fi
    command -v screen >/dev/null 2>&1 || { echo "[GAGAL] tmux maupun screen tidak ada di server" >&2; exit 1; }
    SESI_BE=screen
    local d="/run/screen/S-$(id -un)"
    [ -d /run/screen ] || d="/var/run/screen/S-$(id -un)"
    # folder soket bawaan tidak bisa ditulis (milik akun/admin lain) -> pakai ~/.screen
    if [ -d "$HOME/.screen" ] || { [ -e "$d" ] && [ ! -w "$d" ]; }; then
        export SCREENDIR="$HOME/.screen"
        mkdir -p "$SCREENDIR" && chmod 700 "$SCREENDIR"
    fi
}
sesi_ada() {    # sesi_ada <nama>
    sesi_siapkan
    if [ "$SESI_BE" = tmux ]; then tmux has-session -t "=$1" 2>/dev/null
    else screen -ls 2>/dev/null | grep -qE "^[[:space:]]*[0-9]+\.$1[[:space:]]"; fi
}
sesi_mulai() {  # sesi_mulai <nama> <perintah shell>
    sesi_siapkan
    if [ "$SESI_BE" = tmux ]; then tmux new-session -d -s "$1" "bash -c $(printf '%q' "$2")"
    else screen -dmS "$1" bash -c "$2"; fi
    sleep 1
    sesi_ada "$1"
}
sesi_tutup() {  # sesi_tutup <nama>
    sesi_siapkan
    if [ "$SESI_BE" = tmux ]; then tmux kill-session -t "=$1" 2>/dev/null
    else screen -S "$1" -X quit 2>/dev/null; fi
}
sesi_daftar() { # nama semua sesi, satu per baris
    sesi_siapkan
    if [ "$SESI_BE" = tmux ]; then tmux list-sessions -F '#{session_name}' 2>/dev/null
    else screen -ls 2>/dev/null | sed -n 's/^[[:space:]]*[0-9]*\.\([^[:space:]]*\)[[:space:]].*/\1/p'; fi
}
sesi_cara_buka() {  # teks perintah untuk membuka layar sesi
    sesi_siapkan
    if [ "$SESI_BE" = tmux ]; then echo "tmux attach -t $1   (keluar lagi: Ctrl+B lalu D)"
    else echo "${SCREENDIR:+SCREENDIR=$SCREENDIR }screen -r $1   (keluar lagi: Ctrl+A lalu D)"; fi
}
sesi_buka() {   # buka layar sesi (menggantikan proses ini)
    sesi_siapkan
    if [ "$SESI_BE" = tmux ]; then
        if [ -n "${TMUX:-}" ]; then tmux switch-client -t "=$1"; exit 0; fi
        exec tmux attach -t "=$1"
    fi
    exec screen -x "$1"
}
has_session() { sesi_ada "$1"; }
last_dir() { [ -f "$HASIL/.terakhir" ] && head -n 1 "$HASIL/.terakhir"; }

# ------------------------------------------------------------------ GoFile
gofile_put() {   # $1=file $2=folderId(opsional) $3=token(opsional) -> JSON
    # upload.gofile.io sering menjawab "Error selecting upload server"; kalau begitu
    # langsung ke server regional GoFile (Singapura, Hong Kong, Paris, Phoenix).
    local args=(-sS --retry 3 --retry-delay 10 --connect-timeout 30 -F "file=@$1") h resp=""
    [ -n "$2" ] && args+=(-F "folderId=$2")
    [ -n "$3" ] && args+=(-H "Authorization: Bearer $3")
    for h in upload upload-ap-sgp upload-ap-hkg upload-eu-par upload-na-phx; do
        resp=$(curl "${args[@]}" "https://$h.gofile.io/uploadfile" 2>&1)
        case "$resp" in *'"status":"ok"'*) break ;; esac
        echo "   GoFile $h gagal: $(printf '%s' "$resp" | tr '\n' ' ' | head -c 160) - coba server lain" >&2
        sleep 5
    done
    printf '%s\n' "$resp"
}
is_ok() {
    python3 -c "import json,sys
try: sys.exit(0 if json.load(sys.stdin).get('status')=='ok' else 1)
except Exception: sys.exit(1)"
}
json_get() {
    python3 -c "import json,sys
try: print(json.load(sys.stdin).get('data',{}).get('$1',''))
except Exception: pass"
}
do_upload() {
    local dir files=() f resp folder="" token="${GOFILE_TOKEN:-}" linkfile page
    dir=$(last_dir)
    [ -n "$dir" ] && [ -d "$dir" ] || { err "Belum ada hasil build TWRP di $HASIL"; return 1; }
    linkfile="$dir/link-gofile.txt"
    for f in "$dir"/*.img "$dir"/*.zip "$dir"/info-build.txt; do
        [ -f "$f" ] && files+=("$f")
    done
    [ ${#files[@]} -gt 0 ] || { err "Tidak ada file di $dir untuk diupload"; return 1; }
    info "Upload ${#files[@]} file ke GoFile ($(basename "$dir"))"
    : > "$linkfile"
    for f in "${files[@]}"; do
        info "Upload $(basename "$f") ($(du -h "$f" | cut -f1))"
        resp=$(gofile_put "$f" "$folder" "$token")
        echo "$resp" | is_ok || resp=$(gofile_put "$f" "" "${GOFILE_TOKEN:-}")
        if echo "$resp" | is_ok; then
            [ -n "$folder" ] || folder=$(echo "$resp" | json_get parentFolder)
            [ -n "$token" ] || token=$(echo "$resp" | json_get guestToken)
            page=$(echo "$resp" | json_get downloadPage)
            echo "$(basename "$f")  $page" >> "$linkfile"
        else
            err "Gagal upload $(basename "$f"): $(echo "$resp" | head -c 200)"
            echo "$(basename "$f")  GAGAL" >> "$linkfile"
        fi
    done
    echo
    ok "Link GoFile (buka di browser HP untuk download):"
    cat "$linkfile"
}

# ------------------------------------------------------------------ build (di dalam sesi byobu)
ensure_repo() {
    command -v repo >/dev/null && return 0
    [ -x "$HOME/bin/repo" ] || { mkdir -p "$HOME/bin" && curl -fsSL -o "$HOME/bin/repo" https://storage.googleapis.com/git-repo-downloads/repo && chmod +x "$HOME/bin/repo"; } \
        || die "Gagal mengunduh alat repo"
    export PATH="$HOME/bin:$PATH"
}

do_sync() {
    local i
    ensure_repo
    git config --global user.name >/dev/null 2>&1 || git config --global user.name kingD2N
    git config --global user.email >/dev/null 2>&1 || git config --global user.email "114895723+kingD2N@users.noreply.github.com"
    git config --global color.ui >/dev/null 2>&1 || git config --global color.ui auto   # repo init tidak bertanya warna
    mkdir -p "$SRC" && cd "$SRC" || die "Tidak bisa masuk $SRC"
    # Launcher repo bawaan server (fork Shra1V32) memaksa cookie googlesource -> sync gagal tanpa
    # cookie. Sama seperti skrip build ROM: init memakai git-repo resmi Gerrit; alat repo fork
    # yang tertinggal dari percobaan lama dihapus supaya diganti.
    if [ -d .repo/repo/.git ] && ! git -C .repo/repo config remote.origin.url 2>/dev/null | grep -q GerritCodeReview; then
        rm -rf .repo/repo
    fi
    if [ ! -d .repo/repo ]; then
        info "repo init $MANIFEST_BRANCH (manifest minimal TWRP)"
        repo init --repo-url=https://github.com/GerritCodeReview/git-repo.git --repo-branch=main --no-repo-verify \
            --depth=1 -u "$MANIFEST_URL" -b "$MANIFEST_BRANCH" || die "repo init gagal"
    fi
    for i in 1 2 3; do
        info "repo sync (percobaan $i/3)"
        repo sync -c --no-clone-bundle --no-tags --force-sync ${JOBS:+-j"$JOBS"} && { ok "Sync selesai"; return 0; }
        warn "repo sync gagal, coba lagi"
        sleep 20
    done
    die "repo sync gagal 3x. Cek koneksi/ruang disk lalu coba: bash <(curl -fsSL $RAW/twrp-menu.sh) sync"
}

run_inside() {
    local t0 out stamp dir rc img
    t0=$(date +%s)
    # Jumlah job tidak dibatasi (permintaan pemilik server); JOBS=<angka> hanya bila diisi sendiri.
    JOBS="${JOBS:-}"
    echo "=== Build TWRP ingres mulai $(date '+%d %b %Y %H:%M') | $MANIFEST_BRANCH | tree $TREE_BRANCH | job ${JOBS:-otomatis} ==="
    df -h "$HOME" | tail -n 1
    if [ "${RESYNC:-0}" = 1 ] || [ ! -f "$SRC/build/envsetup.sh" ]; then
        do_sync
    else
        info "Pakai source TWRP yang sudah ada ($SRC). Sync ulang: perintah 'sync'"
    fi
    cd "$SRC" || die "Source TWRP tidak ada di $SRC"

    info "Device tree $TREE_URL ($TREE_BRANCH)"
    rm -rf "$DEVICE_PATH"
    git clone -q --depth=1 -b "$TREE_BRANCH" "$TREE_URL" "$DEVICE_PATH" || die "Gagal clone device tree"
    ok "Device tree: $(git -C "$DEVICE_PATH" log -1 --format='%h %s' | cut -c1-70)"

    # sama dengan workflow: nama di GUI TWRP diganti (string ada di bootable/recovery)
    if grep -rlq "Team Win Recovery Project" bootable/recovery/ 2>/dev/null; then
        grep -rl "Team Win Recovery Project" bootable/recovery/ | xargs sed -i 's/Team Win Recovery Project/Recovery Project™/g'
        ok "Nama TWRP diganti \"Recovery Project™\""
    fi
    # sama dengan workflow: TANPA log merah di TWRP.
    #  - error mount "harmless" setelah flash ROM (super VAB) -> recovery.log
    #  - system/system_ext/product/vendor_dlkm erofs: mount coba ext4 lalu erofs
    #    (penyebab "Failed to mount ... (Invalid argument)")
    #  - error lain tampil warna biasa dengan awalan "Error: " (bukan merah)
    if [ -f "$DEVICE_PATH/patches/twrp_quiet_logs.py" ]; then
        python3 "$DEVICE_PATH/patches/twrp_quiet_logs.py" bootable/recovery \
            && ok "Log merah dihapus: $(grep -l 'ingres-quiet' bootable/recovery/partitionmanager.cpp bootable/recovery/partition.cpp bootable/recovery/gui/console.cpp bootable/recovery/gui/resources.cpp 2>/dev/null | wc -l)/4 file terpasang"
    fi
    # tema Monet Hijau (sama dengan WebUI modul kingD2N): warna ui.xml + gambar hijau
    if [ -f "$DEVICE_PATH/patches/twrp_theme_monet.py" ]; then
        python3 "$DEVICE_PATH/patches/twrp_theme_monet.py" bootable/recovery && ok "Tema Monet Hijau terpasang"
    fi
    # menu Efek Haptic (porting OFOX): kode menu + HAL qcom vibrator untuk motor awinic ingres
    if [ -f "$DEVICE_PATH/patches/twrp_haptic_effects.py" ]; then
        hfx_out=$(python3 "$DEVICE_PATH/patches/twrp_haptic_effects.py" . 2>&1)
        echo "$hfx_out"
        case "$hfx_out" in
            *"Haptic: menu Efek Haptic"*) ok "Menu Efek Haptic terpasang" ;;
            *) warn "Menu Efek Haptic tidak terpasang (lihat pesan di atas), TWRP tetap dibuild" ;;
        esac
    fi
    # tampilan 120: GUI 120 FPS (bawaan TWRP 30) + catat mode panel (Hz) ke recovery.log
    if [ -f "$DEVICE_PATH/patches/recovery_display_120.py" ]; then
        d120_out=$(python3 "$DEVICE_PATH/patches/recovery_display_120.py" bootable/recovery 2>&1)
        echo "$d120_out"
        case "$d120_out" in
            *": GUI 120 FPS |"*) ok "Tampilan 120 FPS terpasang" ;;
            *) warn "Tampilan 120 FPS tidak terpasang (lihat pesan di atas), TWRP tetap 30 FPS" ;;
        esac
    fi

    info "Build recovery.img (lunch $PRODUCT-eng)"
    set +u
    # shellcheck disable=SC1091
    source build/envsetup.sh >/dev/null
    export ALLOW_MISSING_DEPENDENCIES=true LC_ALL=C
    lunch "$PRODUCT-eng" || die "lunch $PRODUCT-eng gagal"
    mka adbd recoveryimage ${JOBS:+-j"$JOBS"}
    rc=$?
    set -u
    out="out/target/product/ingres"
    img="$out/recovery.img"
    if [ "$rc" -ne 0 ] || [ ! -f "$img" ]; then
        err "Build TWRP gagal. Penyebab (kirim screenshot ini):"
        grep -a -n -A10 '^FAILED: ' "$LOG" 2>/dev/null | head -n 30
        grep -a -n -E 'error:|ninja: build stopped' "$LOG" 2>/dev/null | tail -n 10
        exit 1
    fi
    stamp=$(date +%Y%m%d_%H%M)
    dir="$HASIL/twrp-ingres-$stamp"
    mkdir -p "$dir"
    cp -f "$img" "$dir/twrp-ingres-$stamp.img"
    for f in "$out"/*.zip; do [ -f "$f" ] && cp -f "$f" "$dir/"; done
    {
        echo "Recovery    : Recovery Project™ (TWRP) ingres"
        echo "Manifest    : $MANIFEST_BRANCH ($MANIFEST_URL)"
        echo "Device tree : $TREE_URL @ $TREE_BRANCH ($(git -C "$DEVICE_PATH" log -1 --format='%h'))"
        echo "Dibuat      : $(date '+%Y-%m-%d %H:%M %Z') di server ($(uname -n))"
    } > "$dir/info-build.txt"
    (cd "$dir" && sha256sum ./*.img > sha256.txt)
    echo "$dir" > "$HASIL/.terakhir"
    ok "TWRP selesai dalam $(( ($(date +%s) - t0) / 60 )) menit. Hasil: $dir"
    ls -lh "$dir"
    if [ "${GOFILE:-1}" = 1 ]; then
        do_upload
    else
        info "GOFILE=0: tidak diupload. Ambil lewat SFTP, atau upload nanti dengan perintah upload."
    fi
}

# ------------------------------------------------------------------ perintah
start_build() {
    if has_session "$SESSION"; then
        err "Build TWRP masih berjalan (sesi '$SESSION'). Lihat: $(sesi_cara_buka "$SESSION")"
        exit 1
    fi
    command -v python3 >/dev/null || die "python3 tidak ada di server"
    mkdir -p "$(dirname "$SELF")"
    if [[ "$0" == /dev/fd/* || "$0" == /proc/* || ! -f "$0" ]]; then
        curl -fsSL -o "$SELF.new" "$RAW/twrp-menu.sh?$(date +%s)" || die "Gagal unduh twrp-menu.sh"
    else
        cp -f "$0" "$SELF.new"
    fi
    bash -n "$SELF.new" || die "twrp-menu.sh yang diunduh rusak, coba lagi"
    mv -f "$SELF.new" "$SELF"
    [ "${MENU_DRY:-0}" = 1 ] && { echo "DRY: RESYNC=${RESYNC:-0} bash $SELF _run"; exit 0; }
    local envs="RESYNC='${RESYNC:-0}' MANIFEST_BRANCH='$MANIFEST_BRANCH' TREE_BRANCH='$TREE_BRANCH' GOFILE='${GOFILE:-1}' GOFILE_TOKEN='${GOFILE_TOKEN:-}' JOBS='${JOBS:-}'"
    if [ -n "${TMUX:-}" ] || [ -n "${STY:-}" ]; then
        eval "exec env $envs bash \"\$SELF\" _run"
    fi
    sesi_mulai "$SESSION" "cd ~; $envs bash '$SELF' _run; echo; echo 'Selesai. Tekan Enter untuk menutup.'; read" \
        || die "Gagal membuat sesi '$SESSION' ($SESI_BE)"
    ok "Build TWRP berjalan di sesi '$SESSION' ($SESI_BE, aman kalau Termius ditutup)."
    echo "   Lihat layar build : $(sesi_cara_buka "$SESSION")"
    echo "   Cek progres saja  :"
    echo
    echo "bash <(curl -fsSL $RAW/twrp-menu.sh) status"
    echo
}

do_status() {
    local dir
    echo "${c_in}== Build TWRP ingres ==${c_0}"
    if has_session "$SESSION"; then echo "${c_ok}●${c_0} BERJALAN (sesi '$SESSION')"; else echo "○ tidak berjalan"; fi
    if [ -f "$LOG" ]; then
        echo "   Akhir log : $(tail -c 20000 "$LOG" | tr '\r' '\n' | sed "$STRIP" | grep -a -v '^[[:space:]]*$' | tail -n 1 | cut -c1-90)"
        sed "$STRIP" "$LOG" | grep -a -q '\[GAGAL\]' && sed "$STRIP" "$LOG" | grep -a '\[GAGAL\]' | tail -n 3 | sed 's/^/   /'
    fi
    dir=$(last_dir)
    if [ -n "$dir" ] && [ -d "$dir" ]; then
        echo "   Hasil terakhir: $dir"
        ls -1 "$dir" | sed 's/^/     - /'
    fi
}

do_stop() {
    has_session "$SESSION" || { info "Tidak ada build TWRP yang berjalan."; return 0; }
    sesi_tutup "$SESSION"
    ok "Build TWRP dihentikan."
}

do_bersih() {
    has_session "$SESSION" && die "Build TWRP masih berjalan, hentikan dulu (stop)."
    [ -d "$WORK" ] || { info "Tidak ada source TWRP di $WORK"; return 0; }
    echo "Hapus source TWRP $WORK ($(du -sh "$WORK" 2>/dev/null | cut -f1))? Hasil di $HASIL tetap aman."
    read -rp "Ketik YA untuk menghapus: " a
    [ "$a" = YA ] || { echo "Batal."; return 0; }
    rm -rf "$WORK" && ok "Source TWRP dihapus."
}

case "${1:-build}" in
    _run)            run_inside 2>&1 | tee "$LOG"; exit "${PIPESTATUS[0]}" ;;
    build|baru)      start_build ;;
    sync|ulang)      RESYNC=1 start_build ;;
    status|cek)      do_status ;;
    upload)          do_upload ;;
    stop|berhenti)   do_stop ;;
    bersih|clean)    do_bersih ;;
    *) die "Perintah tidak dikenal: $1 (build, sync, status, upload, stop, bersih)" ;;
esac
