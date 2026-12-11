#!/usr/bin/env bash
#
# Menu build ROM ingres (POCO F4 GT) untuk Termius - pilih ROM, pilih perintah, jalan.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/rom-menu.sh)
#
# Langsung tanpa menu (untuk snippet satu klik):
#   bash <(curl -fsSL .../rom-menu.sh) evox            # sync + build
#   bash <(curl -fsSL .../rom-menu.sh) evox status     # perintah lain: build, sync, status, upload, clean, bersih
#   bash <(curl -fsSL .../rom-menu.sh) evox66          # EvoX dengan kernel Linux 6.6 kingD2N (KERNEL66=1)
#   bash <(curl -fsSL .../rom-menu.sh) evox66 cek66    # cek commit source kernel 6.6 + fstab (tanpa build)
#   GAPPS=0 bash <(curl -fsSL .../rom-menu.sh) lunaris # pengaturan ditulis di depan seperti biasa
#   bash <(curl -fsSL .../rom-menu.sh) kunci           # alat server: kunci, backup, pulihkan, disk
#   bash <(curl -fsSL .../rom-menu.sh) twrp            # build TWRP (twrp-menu.sh: build/sync/status/stop/upload)
#   bash <(curl -fsSL .../rom-menu.sh) ofox            # build OrangeFox (menu manifest/branch/varian/patch)
#   bash <(curl -fsSL .../rom-menu.sh) kernel          # menu build kernel (kernel-menu.sh)
#   bash <(curl -fsSL .../rom-menu.sh) kernel-lts      # langsung build kernel LineageOS 24 A17 LTS
#   bash <(curl -fsSL .../rom-menu.sh) kernel-66       # langsung build kernel Linux 6.6 + root (ROM 6.6)
#   bash <(curl -fsSL .../rom-menu.sh) cek-kernel      # cek versi kernel hasil build ROM (cek-kernel.sh)
#
# Pembaruan otomatis:
#  - Menu ini dan script build ROM selalu diunduh versi terbaru dari GitHub.
#  - Versi ROM dipilih otomatis: branch device tree terbaru untuk ROM itu
#    (mis. lunaris-16.2 -> lunaris-17 begitu branch-nya dibuat).
#  - Kalau source resmi ROM sudah punya versi Android lebih baru tapi device tree
#    belum siap, menu memberi tahu. ROM tetap dibuild dengan versi terakhir yang siap.

set -uo pipefail

# [cd-home] Mulai selalu dari folder home: folder terminal saat ini bisa saja sudah
# dihapus (mis. ~/evox setelah bersih), dan git/repo gagal "Unable to read current
# working directory" kalau dijalankan dari folder yang sudah tidak ada.
cd "$HOME" 2>/dev/null || cd /

RAW=https://raw.githubusercontent.com/kingD2N
GH=https://github.com
DEV=android_device_xiaomi_ingres-old

# kunci ; nama ; awalan branch device tree ; branch cadangan ; script ; repo resmi ; pola branch resmi ; pengaturan ;
#   varian bawaan ; daftar varian ; GApps bawaan ; daftar GApps (nilai=label, nilai kosong = tidak ada pilihan)
ROMS=(
    "evox;Evolution X;evox-;evox-cnb;build-evox.sh;Evolution-X/manifest;^[a-z]{3}$;;user;user,userdebug;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    "los24;LineageOS;lineage-;lineage-24.0;build-ingres.sh;LineageOS/android;^lineage-[0-9]+\.[0-9]+$;;user;user,userdebug;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    "pixelos;PixelOS;pixelos-;pixelos-17;build-pixelos.sh;PixelOS-AOSP/android_manifest;^(fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty)$;;user;user,userdebug,both;;=GApps bawaan (tidak ada vanilla)"
    "lunaris;Lunaris;lunaris-;lunaris-16.2;build-lunaris.sh;Lunaris-AOSP/android;^[0-9]+(\.[0-9]+)?$;;userdebug;user,userdebug,both;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    "alpha;AlphaDroid;alpha-;alpha-16.2;build-alpha.sh;AlphaDroid-Project/manifest;^alpha-[0-9]+(\.[0-9]+)?$;;userdebug;user,userdebug,both;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    "axion;AxionOS;axion-;axion-23.2;build-axion.sh;AxionAOSP/android;^lineage-[0-9]+\.[0-9]+$;;user;user,userdebug;gms;gms=GApps lengkap,pico=GApps minimal,core=GApps inti,0=Vanilla"
    "ascp;ASCP;ascp-;ascp-17;build-ascp.sh;Pixelify-AOSP/platform_manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;;=GApps bawaan (tidak ada vanilla)"
    "infinity;Infinity X;infinity-;infinity-17;build-infinity.sh;ProjectInfinity-X/manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    "uwu;uwuAOSP;uwu-;uwu-17.0;build-uwu.sh;uwuAOSP/platform_manifests;^uwu-[0-9]+(\.[0-9]+)?$;;user;user,userdebug;;=GApps bawaan (tidak ada vanilla)"
    "aospa;AOSPA;;;build-aospa.sh;;;ROM=aospa;user;user,userdebug;;=GApps bawaan (tidak ada vanilla)"
    "penguin;PenguinOS;;;build-aospa.sh;;;ROM=penguin;user;user,userdebug;;=Bawaan PenguinOS,1=GApps,0=Vanilla"
    "crdroid;crDroid;crdroid-;crdroid-17.0;build-crdroid.sh;crdroidandroid/android;^[0-9]+\.[0-9]+$;;user;user,userdebug;;=Vanilla saja (crDroid tanpa GApps)"
    "rros;ResurrectedRemix OS;rros-;rros-17.0;build-rros.sh;ResurrectedRemixOS/manifest;^rr-[0-9]+\.[0-9]+$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    "derpfest;DerpFest;derpfest-;derpfest-17;build-derpfest.sh;DerpFest-AOSP/android_manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;;=GApps bawaan (tidak ada vanilla)"
    "clover;The Clover Project;clover-;clover-17;build-clover.sh;The-Clover-Project/manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    # Source dan sesi sama dengan EvoX biasa; sync di sini memindah source ke kernel 6.6,
    # sync lewat "Evolution X" biasa (kernel 1) mengembalikannya ke 5.10.
    "evox66;Evolution X + kernel Linux 6.6 kingD2N;evox-;evox-cnb;build-evox.sh;Evolution-X/manifest;^[a-z]{3}$;KERNEL66=1;user;user,userdebug;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
)
ALIASES="evox6=evox66 evox6.6=evox66 k66=evox66 kernel66=evox66 rr=rros resurrected=rros remix=rros resurrectedremix=rros crdroidandroid=crdroid cr=crdroid lineage=los24 los=los24 pixel=pixelos alphadroid=alpha infinityx=infinity uwuaosp=uwu derp=derpfest derpfestaosp=derpfest cloverproject=clover theclover=clover ttd=los24 tandatangan=los24 lineagettd=los24 los24sign=los24 signed=los24 los24ttd=los24"
# Branch device tree yang dilewati (source resmi privat / belum bisa dibuild)
BLOCKED=" alpha-17.0 evox-cnb-6.6 "   # evox-cnb-6.6 = device tree kernel 6.6 (dipakai lewat KERNEL66=1 / menu evox66)
ACTIONS=(
    "|sync + build (dari awal)"
    "build|build saja (lanjut build sebelumnya)"
    "status|lihat progres build yang sedang jalan"
    "sync|sync source saja"
    "upload|upload ulang hasil ke GoFile"
    "clean|hapus hasil build lama (out/)"
    "bersih|hapus source ROM LAIN (ROM pilihan tetap aman, ada konfirmasi YA)"
)

c_ok=$'\e[1;32m'; c_in=$'\e[1;34m'; c_wr=$'\e[1;33m'; c_er=$'\e[1;31m'; c_0=$'\e[0m'
die() { echo "${c_er}[GAGAL]${c_0} $*" >&2; exit 1; }
info() { echo "${c_in}[..]${c_0} $*"; }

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

# Nomor versi Android dari nama branch, untuk dibandingkan: 17, 16.2, lineage-24.0,
# seventeen, cnb (kode huruf: u=14 v=15 b=16 c=17 d=18 ...). Gagal kalau tidak dikenali.
verkey() {
    local s="$1" n major minor=0 l
    case "$s" in
        fourteen) major=14 ;; fifteen) major=15 ;; sixteen) major=16 ;; seventeen) major=17 ;;
        eighteen) major=18 ;; nineteen) major=19 ;; twenty) major=20 ;;
        *[0-9]*)
            n=$(grep -oE '[0-9]+(\.[0-9]+)?' <<<"$s" | tail -n 1)
            major=${n%%.*}; [ "$n" != "$major" ] && minor=${n#*.} ;;
        [a-z][a-z][a-z])
            l=$(printf '%d' "'${s:0:1}")
            if [ "$l" -ge 117 ]; then major=$((14 + l - 117)); else major=$((16 + l - 98)); fi ;;
        *) return 1 ;;
    esac
    printf '%04d.%04d\n' "$((10#$major))" "$((10#$minor))"
}

# Branch dengan versi tertinggi dari daftar (satu per baris).
newest() {
    local b k best="" bestk=""
    while read -r b; do
        [ -n "$b" ] || continue
        k=$(verkey "$b") || continue
        if [ -z "$bestk" ] || [[ "$k" > "$bestk" ]]; then best="$b"; bestk="$k"; fi
    done
    echo "$best"
}

heads() { timeout 40 git ls-remote --heads "$1" 2>/dev/null | sed 's|.*refs/heads/||'; }

find_rom() {
    local r k="$1" a
    for a in $ALIASES; do [ "${a%%=*}" = "$k" ] && k="${a#*=}"; done
    for r in "${ROMS[@]}"; do
        [ "${r%%;*}" = "$k" ] && { echo "$r"; return 0; }
    done
    return 1
}

# Kernel yang sedang ada di source EvoX: 66 / 510 / kosong (belum ada source)
evox_kernel() {
    local d="${SRC:-$HOME/evox}"
    [ -d "$d/.repo" ] || return 0
    if [ -d "$d/kernel/platform/kernel-6.6/vendor/xiaomi/sm8450-kernel" ]; then echo 66; else echo 510; fi
}

# ROM yang tidak tampil di daftar bernomor (tetap bisa dipakai langsung lewat namanya)
HIDDEN=" "

pick_rom() {
    local i=1 j r n k vis=()
    k=$(evox_kernel)
    echo "${c_in}== Pilih ROM ==${c_0}  (semua ROM ditandatangani kingD2N)" >&2
    for j in "${!ROMS[@]}"; do
        r="${ROMS[$j]}"
        [[ "$HIDDEN" == *" ${r%%;*} "* ]] && continue
        vis+=("$j")
        n="${r#*;}"; printf '  %2d) %s' $i "${n%%;*}" >&2
        if [ "${r%%;*}" = evox ]; then
            case "$k" in
                66)  printf '  [source: kernel 6.6]' >&2 ;;
                510) printf '  [source: kernel 5.10]' >&2 ;;
            esac
            printf '  (kernel 5.10 / 6.6 dipilih setelah ini)' >&2
        elif [ "${r%%;*}" = evox66 ]; then
            [ "$k" = 66 ] && printf '  [source: kernel 6.6]' >&2
        fi
        echo >&2
        i=$((i + 1))
    done
    echo "${c_in}== Server ==${c_0}" >&2
    echo "   0) Lihat semua build yang sedang berjalan" >&2
    echo "   k) Kunci tanda tangan: cek / backup / pulihkan" >&2
    echo "   d) Ruang disk & folder ROM di server" >&2
    echo "   v) Cek versi kernel hasil build ROM" >&2
    echo "${c_in}== Kernel ==${c_0}" >&2
    echo "  kl) Build kernel LineageOS 24 A17 LTS (kernel ROM terbaru + KernelSU & fitur seperti MIX)" >&2
    echo "  k6) Build kernel Linux 6.6 + root (untuk ROM 6.6 / EvoX 6.6, fitur seperti MIX)" >&2
    echo "  kr) Build kernel (Melt / LineageOS 24 / Stock HyperOS / Avalon)" >&2
    echo "${c_in}== Recovery ==${c_0}" >&2
    echo "  tw) Build TWRP (Recovery Project™, twrp-12.1)" >&2
    echo "  of) Build OrangeFox (fox_12.1 / fox_16.0 / fox_14.1)" >&2
    read -rp "Nomor ROM / huruf: " n
    case "$n" in
        0) echo status; return 0 ;;
        kl|KL|lts) echo kernel-lts; return 0 ;;
        k6|K6) echo kernel-66; return 0 ;;
        kr|KR|kernel) echo kernel; return 0 ;;
        tw|TW|twrp) echo twrp; return 0 ;;
        of|OF|ofox|orangefox) echo ofox; return 0 ;;
        k|K) echo tools:kunci; return 0 ;;
        d|D) echo tools:disk; return 0 ;;
        v|V) echo kcek; return 0 ;;
    esac
    [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#vis[@]} ] || die "Pilihan ROM tidak ada"
    echo "${ROMS[${vis[$((n - 1))]}]}"
}

pick_action() {
    local i=1 a n acts=("${ACTIONS[@]}")
    # EvoX: perintah tambahan cek source kernel 6.6
    case "${1:-}" in evox|evox66) acts+=("cek66|cek source kernel 6.6 (commit di server vs GitHub + fstab)") ;; esac
    echo "${c_in}== Pilih perintah ==${c_0}" >&2
    for a in "${acts[@]}"; do
        printf '  %d) %s\n' $i "${a#*|}" >&2
        i=$((i + 1))
    done
    read -rp "Nomor perintah [1]: " n
    n="${n:-1}"
    [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#acts[@]} ] || die "Pilihan perintah tidak ada"
    a="${acts[$((n - 1))]}"
    echo "${a%%|*}"
}

args=()
extra=""
STATUS_URL="$RAW/Device_ingres_aospa/main/termius/build-status.sh"
KCEK_URL="$RAW/Device_ingres_aospa/main/termius/cek-kernel.sh"
TOOLS_URL="$RAW/Device_ingres_aospa/main/termius/server-tools.sh"
KERNEL_URL="$RAW/Device_ingres_aospa/main/termius/kernel-menu.sh"
TWRP_URL="$RAW/Device_ingres_aospa/main/termius/twrp-menu.sh"
OFOX_URL="$RAW/device_xiaomi_ingres_recovery/OFOX/server/build_ofox_ingres.sh"
# OrangeFox: script kingD2N/device_xiaomi_ingres_recovery (branch OFOX) punya menu sendiri ->
# dijalankan di sesi 'ofox' (tmux/screen) lalu langsung dibuka, supaya menunya bisa dipilih dan
# build tetap jalan kalau Termius ditutup.
ofox() {
    local f="$HOME/build_ofox_ingres.sh" a q=""
    curl -fsSL -o "$f.new" "$OFOX_URL?$(date +%s)" || die "Gagal unduh script OrangeFox, coba lagi sebentar"
    bash -n "$f.new" || die "Script OrangeFox yang diunduh rusak, coba lagi"
    mv -f "$f.new" "$f"
    for a in "$@"; do q="$q '${a//\'/}'"; done
    git config --global --get color.ui >/dev/null 2>&1 || git config --global color.ui auto
    if [ -n "${TMUX:-}" ] || [ -n "${STY:-}" ]; then exec bash "$f" "$@"; fi
    if sesi_ada ofox; then
        info "Build OrangeFox sudah berjalan, membuka layarnya: $(sesi_cara_buka ofox)"
        sesi_buka ofox
    fi
    [ "${MENU_DRY:-0}" = 1 ] && { echo "DRY: bash $f$q"; exit 0; }
    sesi_mulai ofox "cd ~; RESYNC='${RESYNC:-0}' bash '$f'$q 2>&1 | tee '$HOME/build-ofox.log'; echo; echo 'Selesai. Tekan Enter untuk menutup.'; read" \
        || die "Gagal membuat sesi 'ofox' ($SESI_BE)"
    info "OrangeFox jalan di sesi 'ofox'. Pilih menu; untuk keluar tanpa menghentikan build: $(sesi_cara_buka ofox | sed 's/.*(keluar lagi: //; s/)$//')"
    sleep 2
    sesi_buka ofox
}
# Jalankan skrip dari GitHub. Kalau unduhan gagal (jaringan/raw GitHub), berhenti dengan
# pesan jelas; "exec bash <(curl ...)" biasa diam-diam tidak menjalankan apa pun.
rrun() {
    local u="$1" s
    shift
    s=$(curl -fsSL "$u?$(date +%s)") && [ -n "$s" ] || die "Gagal unduh ${u##*/}, coba lagi sebentar"
    exec bash <(printf '%s\n' "$s") "$@"
}
tools() {
    curl -fsSL -o "$HOME/server-tools.sh" "$TOOLS_URL?$(date +%s)" || die "Gagal unduh alat server, coba lagi sebentar"
    exec bash "$HOME/server-tools.sh" "$@"
}
case "${1:-}" in
    status) rrun "$STATUS_URL" ;;
    live)   rrun "$STATUS_URL" w ;;
    cek-kernel|kcek|versi) shift; rrun "$KCEK_URL" "$@" ;;
    kunci|keys|backup|pulihkan|restore|disk|cekttd|cek-ttd) tools "$@" ;;
    kernel|kr) shift; rrun "$KERNEL_URL" "$@" ;;
    kernel-lts|klts|kl) rrun "$KERNEL_URL" lts ;;
    kernel-66|k6) rrun "$KERNEL_URL" k6 ;;
    twrp|tw) shift; rrun "$TWRP_URL" "$@" ;;
    ofox|of|orangefox) shift; ofox "$@" ;;
esac
if [ $# -ge 1 ]; then
    rom=$(find_rom "$1") || die "ROM '$1' tidak dikenal. Pilihan: $(printf '%s ' "${ROMS[@]%%;*}")"
    action="${2:-}"
    extra=""
    shift $(( $# >= 2 ? 2 : 1 ))
    args=("$@")
else
    rom=$(pick_rom) || exit 1
    [ "$rom" = status ] && rrun "$STATUS_URL"
    [ "$rom" = kcek ] && rrun "$KCEK_URL"
    [ "$rom" = kernel ] && rrun "$KERNEL_URL"
    [ "$rom" = kernel-lts ] && rrun "$KERNEL_URL" lts
    [ "$rom" = kernel-66 ] && rrun "$KERNEL_URL" k6
    [ "$rom" = twrp ] && rrun "$TWRP_URL"
    [ "$rom" = ofox ] && ofox
    case "$rom" in tools:*) tools "${rom#tools:}" ;; esac
    action=$(pick_action "${rom%%;*}") || exit 1
    interactive=1
fi

IFS=';' read -r key name prefix fallback sname official pattern preset vdef vlist gdef glist <<<"$rom"

# EvoX lewat menu: pilih kernel 5.10 (bawaan) atau 6.6 kingD2N.
# Bawaan pilihan = kernel yang sedang ada di source, supaya "build saja" tidak salah kernel.
if [ "${interactive:-0}" = 1 ] && [ "$key" = evox ]; then
    ksrc=$(evox_kernel)
    case "$action" in
        ""|sync)
            echo "${c_in}== Pilih kernel EvoX ==${c_0}  (source sekarang: ${ksrc:+kernel }${ksrc:-belum ada})" | sed 's/kernel 510/kernel 5.10/; s/kernel 66/kernel 6.6/'
            echo "  1) Linux 5.10 (bawaan, stabil)"
            echo "  2) Linux 6.6 kingD2N (kernel, devicetree & modul vendor ingres)"
            d=1; [ "$ksrc" = 66 ] && d=2
            read -rp "Nomor kernel [$d]: " n; n="${n:-$d}"
            case "$n" in
                1) preset="$preset KERNEL66=0" ;;
                2) preset="$preset KERNEL66=1"; name="$name + kernel 6.6" ;;
                *) die "Pilihan kernel tidak ada" ;;
            esac
            ;;
        build)
            if [ "$ksrc" = 66 ]; then
                preset="$preset KERNEL66=1"; name="$name + kernel 6.6"
                info "Build memakai source yang ada: kernel 6.6 (ganti kernel: pilih 1) sync + build)"
            else
                info "Build memakai source yang ada: kernel 5.10 (ganti ke 6.6: pilih 1) sync + build, lalu kernel 2)"
            fi
            ;;
    esac
fi
case " $preset " in
    *" KERNEL66=1 "*)
        info "Kernel: Linux 6.6 kingD2N. Source EvoX dipakai bersama: sync di sini pindah ke 6.6,"
        info "        kembali ke 5.10: EvoX → sync + build → kernel 1)."
        info "        Commit source 6.6 & fstab dicek otomatis setelah sync dan sebelum build." ;;
esac

# Pilih varian & GApps (hanya untuk perintah yang membuild, dan hanya lewat menu)
chosen=""
if [ "${interactive:-0}" = 1 ] && { [ -z "$action" ] || [ "$action" = build ]; }; then
    vs=(${vlist//,/ })
    echo "${c_in}== Pilih varian ==${c_0}"
    i=1; d=1
    for v in "${vs[@]}"; do
        case "$v" in
            user) label="user (rilis)" ;; userdebug) label="userdebug (debug, adb root)" ;;
            both) label="user + userdebug sekaligus" ;; *) label="$v" ;;
        esac
        [ "$v" = "$vdef" ] && { label="$label  [bawaan]"; d=$i; }
        printf '  %d) %s\n' $i "$label"; i=$((i + 1))
    done
    read -rp "Nomor varian [$d]: " n; n="${n:-$d}"
    [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#vs[@]} ] || die "Pilihan varian tidak ada"
    chosen="VARIANT=${vs[$((n - 1))]}"

    IFS=',' read -ra gs <<<"$glist"
    if [ ${#gs[@]} -gt 1 ]; then
        echo "${c_in}== Pilih GApps / Vanilla ==${c_0}"
        i=1; d=1
        for g in "${gs[@]}"; do
            label="${g#*=}"
            [ "${g%%=*}" = "$gdef" ] && { label="$label  [bawaan]"; d=$i; }
            printf '  %d) %s\n' $i "$label"; i=$((i + 1))
        done
        read -rp "Nomor GApps [$d]: " n; n="${n:-$d}"
        [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#gs[@]} ] || die "Pilihan GApps tidak ada"
        g="${gs[$((n - 1))]%%=*}"
        [ -n "$g" ] && chosen="$chosen GAPPS=$g"
    else
        echo "GApps: ${glist#*=}"
    fi

    echo "${c_in}== Tanda tangan ==${c_0}"
    nk=$(find "$HOME/.ingres-keys" -maxdepth 1 -name '*.pk8' 2>/dev/null | wc -l)
    echo "  1) kingD2N (kunci LineageOS, ~/.ingres-keys)  [bawaan]"
    echo "  2) kunci bawaan ROM (SIGN=0)"
    [ "$nk" -gt 0 ] || echo "${c_wr}[!!]${c_0} Kunci belum ada di server: pulihkan dulu lewat menu k, atau build ini membuat kunci BARU."
    read -rp "Nomor tanda tangan [1]: " n
    case "${n:-1}" in
        1) ;;
        2) chosen="$chosen SIGN=0" ;;
        *) die "Pilihan tanda tangan tidak ada" ;;
    esac

    echo "Pengaturan tambahan (kosongkan kalau tidak ada), contoh: DECRYPT=0 GOFILE=0"
    read -rp "> " extra
elif [ "${interactive:-0}" = 1 ] && [ "$action" = sync ]; then
    # Pengaturan yang berlaku saat sync (mis. KERNEL_LTS=1) juga harus bisa
    # diisi waktu "sync saja"; tanpa ini sync selalu kembali ke kernel bawaan.
    echo "Pengaturan tambahan untuk sync (kosongkan kalau tidak ada), contoh: KERNEL_LTS=1"
    read -rp "> " extra
fi

opts=()
for kv in $preset $chosen $extra; do
    [[ "$kv" =~ ^[A-Z_][A-Z0-9_]*=[A-Za-z0-9_./~:-]*$ ]] || die "Pengaturan '$kv' tidak valid (tulis seperti GAPPS=0)"
    [[ "$kv" == *=~/* ]] && kv="${kv%%=*}=$HOME/${kv#*=~/}"
    opts+=("$kv")
done

# ---------------------------------------------- pilih versi ROM otomatis
if [ -n "$prefix" ]; then
    branch=""
    devheads=$(heads "$GH/kingD2N/$DEV")
    if [ -n "$devheads" ]; then
        branch=$(grep "^${prefix}" <<<"$devheads" | while read -r b; do
                     [[ "$BLOCKED" == *" $b "* ]] && continue
                     k=$(verkey "${b#"$prefix"}") && echo "$k $b"
                 done | sort | tail -n 1 | cut -d' ' -f2)
    fi
    [ -n "$branch" ] || branch="$fallback"
    path="$DEV/$branch/$sname"
    echo "${c_in}[..]${c_0} $name: versi device tree terbaru = $branch"

    # Bandingkan dengan source resmi
    if [ -n "$official" ]; then
        top=$(heads "$GH/$official" | grep -E "$pattern" | newest)
        # Branch baru kadang cuma salinan manifest lama (revisi bawaan masih versi
        # sebelumnya, mis. AxionOS lineage-24.0 -> lineage-23.2): pakai revisi aslinya.
        if [ -n "$top" ]; then
            real=$(curl -fsSL "https://raw.githubusercontent.com/$official/$top/default.xml" 2>/dev/null \
                   | grep -oE '<default[^>]*revision="(refs/heads/)?[^"]+"' \
                   | grep -oE 'revision="[^"]+"' | sed -E 's|revision="(refs/heads/)?||; s|"$||' | head -n 1)
            if [ -n "$real" ] && [ "$real" != "$top" ] && grep -qE "$pattern" <<<"$real"; then
                top="$real"
            fi
        fi
        mine=$(verkey "${branch#"$prefix"}" 2>/dev/null || true)
        if [ -n "$top" ] && [ -n "$mine" ]; then
            if [[ "$(verkey "$top")" > "$mine" ]]; then
                echo "${c_wr}[BARU]${c_0} Source resmi $name sudah punya versi lebih baru: branch '$top'."
                echo "       Device tree ingres untuk versi itu belum siap, jadi yang dibuild tetap $branch."
                echo "       Minta dibuatkan dulu (sebut: \"$name rilis $top\")."
            else
                echo "${c_ok}[OK]${c_0} Sudah versi terbaru dari source resmi ($top)."
            fi
        fi
    fi
else
    path="Device_ingres_aospa/main/$sname"
fi

# ---------------------------------------------- cek akun server sebelum sync/build
# repo init di folder home baru bertanya "Enable color display in this user account (y/N)?".
# Di sesi latar pertanyaan itu menunggu jawaban selamanya (sync tidak pernah mulai), jadi
# warna diatur sekali di sini.
if [ "${MENU_DRY:-0}" != 1 ]; then
    git config --global --get color.ui >/dev/null 2>&1 || git config --global color.ui auto
fi
# Token GitHub: tanpa token, GitHub bisa menolak sync dari server (error 403).
if [ -z "$action" ] || [ "$action" = sync ]; then
    if ! grep -q '@github\.com' "$HOME/.git-credentials" 2>/dev/null; then
        echo "${c_wr}[!!]${c_0} Belum ada token GitHub di akun ini: sync bisa ditolak GitHub (error 403)."
        if [ "${interactive:-0}" = 1 ] && [ "${MENU_DRY:-0}" != 1 ]; then
            read -rp "Pasang token sekarang? [Y/n] " a
            case "$a" in
                n|N) info "Lanjut tanpa token" ;;
                *) bash <(curl -fsSL "$RAW/Device_ingres_aospa/main/termius/github-token.sh?$(date +%s)") \
                       || die "Token belum terpasang. Ulangi menu setelah token siap." ;;
            esac
        else
            echo "       Pasang: bash <(curl -fsSL $RAW/Device_ingres_aospa/main/termius/github-token.sh)"
        fi
    fi
fi
# Kunci tanda tangan: tanpa kunci, build membuat kunci BARU dan ROM-nya tidak bisa di-flash
# di atas ROM lama tanpa format data. Berhenti kecuali diminta (ketik BARU / KEYS_BARU=1).
sign_on=1; kdir="${KEYS_DIR:-$HOME/.ingres-keys}"; keys_baru="${KEYS_BARU:-0}"
[ "${SIGN:-1}" = 0 ] && sign_on=0
for kv in "${opts[@]+"${opts[@]}"}"; do
    case "$kv" in
        SIGN=0) sign_on=0 ;;
        KEYS_DIR=*) kdir="${kv#KEYS_DIR=}" ;;
        KEYS_BARU=1) keys_baru=1 ;;
    esac
done
if [ "$sign_on" = 1 ] && { [ -z "$action" ] || [ "$action" = build ]; } \
    && [ "$(find "$kdir" -maxdepth 1 -name '*.pk8' 2>/dev/null | wc -l)" -eq 0 ]; then
    echo "${c_wr}[!!]${c_0} Kunci tanda tangan kingD2N belum ada di $kdir."
    echo "       Build tanpa kunci membuat kunci BARU: ROM-nya tidak bisa di-flash di atas ROM lama tanpa format data."
    echo "       Pulihkan dulu: upload ingres-keys-backup-*.tgz lewat SFTP ke $HOME, lalu menu k (pulihkan)"
    echo "       atau: bash <(curl -fsSL $RAW/Device_ingres_aospa/main/termius/setup-server.sh)"
    if [ "$keys_baru" != 1 ]; then
        if [ "${interactive:-0}" = 1 ] && [ "${MENU_DRY:-0}" != 1 ]; then
            read -rp "Ketik BARU untuk tetap build dengan kunci baru, Enter untuk batal: " a
            [ "$a" = BARU ] || die "Dibatalkan. Pulihkan kunci dulu."
        else
            die "Build dibatalkan: kunci belum ada (paksa kunci baru: tambahkan KEYS_BARU=1)"
        fi
    fi
fi

script="$HOME/$sname"
echo "${c_in}[..]${c_0} Unduh script terbaru: $name"
curl -fsSL -o "$script.new" "$RAW/$path?$(date +%s)" || die "Gagal unduh $RAW/$path"
bash -n "$script.new" || die "Script yang diunduh rusak, coba lagi"
mv -f "$script.new" "$script"

echo "${c_ok}[OK]${c_0} bash $script ${action:-(sync + build)} ${args[*]:-} ${opts[*]:-}"
[ "${MENU_DRY:-0}" = 1 ] && { echo "DRY: $path ${action:-} ${args[*]:-}"; exit 0; }

# Sesi build dibuat di sini (tmux/screen, lihat sesi_siapkan). Skrip build-<rom>.sh yang jalan
# di dalam sesi langsung build tanpa membuat sesi sendiri ("byobu new-session" gaya tmux di
# skrip itu tidak jalan kalau byobu server memakai backend screen).
sess=$(sed -n 's/^SESSION="\([^"]*\)".*/\1/p' "$script" | head -n 1)
sess="${sess:-$key}"
# Build benar-benar jalan = proses "bash .../build-<rom>.sh [aksi]" masih hidup. Sesi yang
# isinya tinggal "Selesai. Tekan Enter untuk menutup." bukan build aktif.
build_hidup() { pgrep -u "$(id -u)" -f "^bash [^ ]*$(basename "$script" | sed 's/\./\\./g')( |\$)" >/dev/null 2>&1; }
if [ "${action:-}" = status ]; then
    bash "$script" status "${args[@]}" | grep -v 'sesi byobu'
    if sesi_ada "$sess" && build_hidup; then echo "Sesi '$sess' masih berjalan. Lihat layar: $(sesi_cara_buka "$sess")"
    elif sesi_ada "$sess"; then echo "Sesi '$sess' ada, tapi build-nya sudah selesai/berhenti. Lihat layar: $(sesi_cara_buka "$sess")"
    else echo "Tidak ada sesi '$sess' (build tidak sedang jalan)."; fi
    exit 0
fi
case "${action:-}" in
    ""|build|sync|upload)
        if [ -z "${TMUX:-}" ] && [ -z "${STY:-}" ]; then
            if sesi_ada "$sess" && ! build_hidup; then
                info "Sesi '$sess' dari build sebelumnya sudah selesai - ditutup otomatis."
                sesi_tutup "$sess"; sleep 1
            fi
            if sesi_ada "$sess"; then
                echo "${c_wr}[!!]${c_0} Build $name masih berjalan di sesi '$sess' (satu build per akun)."
                if [ "${interactive:-0}" = 1 ]; then
                    echo "  1) Lihat layar build itu"
                    echo "  2) Hentikan build itu, lalu mulai yang baru"
                    echo "  0) Batal"
                    read -rp "Nomor [1]: " a
                    case "${a:-1}" in
                        1) sesi_buka "$sess" ;;
                        2) sesi_tutup "$sess"; sleep 2
                           sesi_ada "$sess" && die "Sesi '$sess' tidak bisa ditutup"
                           info "Build lama dihentikan." ;;
                        *) exit 0 ;;
                    esac
                else
                    die "Lihat layar: $(sesi_cara_buka "$sess")"
                fi
            fi
            cmd="cd ~;"
            [ ${#opts[@]} -gt 0 ] && cmd="$cmd env$(printf ' %q' "${opts[@]}")"
            cmd="$cmd bash $(printf '%q' "$script")"
            [ -n "${action:-}" ] && cmd="$cmd $(printf '%q' "$action")"
            [ ${#args[@]} -gt 0 ] && cmd="$cmd$(printf ' %q' "${args[@]}")"
            cmd="$cmd; echo; echo 'Selesai. Tekan Enter untuk menutup.'; read"
            sesi_mulai "$sess" "$cmd" || die "Gagal membuat sesi '$sess' ($SESI_BE). Kirim pesan di atas untuk diperiksa."
            echo "${c_ok}[OK]${c_0} Build berjalan di sesi '$sess' ($SESI_BE, aman kalau Termius ditutup)."
            echo "   Lihat layar build : $(sesi_cara_buka "$sess")"
            echo "   Cek progres saja  : menu ROM ini → 3) lihat progres"
            exit 0
        fi ;;
esac
if [ ${#opts[@]} -gt 0 ]; then
    exec env "${opts[@]}" bash "$script" ${action:+"$action"} "${args[@]}"
else
    exec bash "$script" ${action:+"$action"} "${args[@]}"
fi
