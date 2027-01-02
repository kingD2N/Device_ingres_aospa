#!/usr/bin/env bash
#
# Menu build ROM ingres (POCO F4 GT) untuk Termius - pilih ROM, pilih perintah, jalan.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/rom-menu.sh)
#
# Langsung tanpa menu (untuk snippet satu klik):
#   bash <(curl -fsSL .../rom-menu.sh) evox            # sync + build
#   bash <(curl -fsSL .../rom-menu.sh) mixos           # MIX OS (ROM kingD2N, repo private; akses disiapkan otomatis)
#   bash <(curl -fsSL .../rom-menu.sh) evox status     # perintah lain: build, sync, status, upload, clean, bersih
#   bash <(curl -fsSL .../rom-menu.sh) evox66          # EvoX dengan kernel Linux 6.6 kingD2N (KERNEL66=1)
#   bash <(curl -fsSL .../rom-menu.sh) evox66 cek66    # cek commit source kernel 6.6 + fstab (tanpa build)
#   bash <(curl -fsSL .../rom-menu.sh) rros66          # RROS dengan kernel Linux 6.6 kingD2N (KERNEL66=1)
#   bash <(curl -fsSL .../rom-menu.sh) rros66 cek66    # cek source RROS kernel 6.6 (tanpa build)
#   bash <(curl -fsSL .../rom-menu.sh) lunarisdolby    # Lunaris dengan Dolby A17 (DOLBY=1); bawaan Lunaris: JamesDSP
#   bash <(curl -fsSL .../rom-menu.sh) lunarisghosuto  # Lunaris dengan Dolby Ghosuto 16 lama (DOLBY=1 DOLBY_A17=0)
#   GAPPS=0 bash <(curl -fsSL .../rom-menu.sh) lunaris # pengaturan ditulis di depan seperti biasa
#   (sync/build ditolak kalau ROM lain masih di-build: server mengizinkan satu build per akun)
#   bash <(curl -fsSL .../rom-menu.sh) kunci           # alat server: kunci, backup, pulihkan, disk
#   bash <(curl -fsSL .../rom-menu.sh) twrp            # build TWRP (twrp-menu.sh: build/sync/status/stop/upload)
#   bash <(curl -fsSL .../rom-menu.sh) ofox            # build OrangeFox (menu manifest/branch/varian/patch)
#   bash <(curl -fsSL .../rom-menu.sh) ofox zip        # zip rilis OrangeFox dari recovery.img terakhir (tanpa build)
#   bash <(curl -fsSL .../rom-menu.sh) kernel          # menu build kernel (kernel-menu.sh)
#   bash <(curl -fsSL .../rom-menu.sh) kernel-mixos    # langsung build kernel MIX OS + root
#   bash <(curl -fsSL .../rom-menu.sh) kernel-lts      # langsung build kernel LineageOS 24 A17 LTS
#   bash <(curl -fsSL .../rom-menu.sh) kernel-66       # langsung build kernel Linux 6.6 + root (ROM 6.6)
#   bash <(curl -fsSL .../rom-menu.sh) cek-kernel      # cek versi kernel hasil build ROM (cek-kernel.sh)
#   bash <(curl -fsSL .../rom-menu.sh) catatan         # catatan perbaikan semua ROM (GitHub vs source server)
#   bash <(curl -fsSL .../rom-menu.sh) parts           # Ingres Parts terbaru ke semua source ROM (parts cek = status saja)
#   bash <(curl -fsSL .../rom-menu.sh) layar           # lihat layar build yang sedang jalan (tmux attach)
#   bash <(curl -fsSL .../rom-menu.sh) layar rros      # langsung layar build sesi 'rros'
#   CATATAN=0 bash <(curl -fsSL .../rom-menu.sh) rros  # tanpa catatan perbaikan (lebih cepat)
#
# Catatan perbaikan:
#  - Setiap fitur/perbaikan yang di-push ke device tree ROM langsung tampil di menu (judul
#    commit terbaru), dengan tanda: ✓ sudah ada di source server, ● belum (perlu sync + build).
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
    # ROM kingD2N, dasar LineageOS 24. Bagian khususnya di repo private MIX-OS (diambil mixos.sh); skrip
    # build-nya build-ingres.sh LineageOS, disimpan sebagai build-mixos.sh. Dikunci ke lineage-24.0.
    "mixos;MIX OS;lineage-24.0;lineage-24.0;build-mixos.sh;;;MIXOS_DIR=~/.mixos SRC=~/mixos;user;user,userdebug;1;1=GApps (GMS),0=Vanilla,both=GApps + Vanilla"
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
    "crdroid;crDroid;crdroid-;crdroid-17.0;build-crdroid.sh;crdroidandroid/android;^[0-9]+\.[0-9]+$;;user;user,userdebug;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    "rros;ResurrectedRemix OS;rros-;rros-17.0;build-rros.sh;ResurrectedRemixOS/manifest;^rr-[0-9]+\.[0-9]+$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    "derpfest;DerpFest;derpfest-;derpfest-17;build-derpfest.sh;DerpFest-AOSP/android_manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;;=GApps bawaan (tidak ada vanilla)"
    "clover;The Clover Project;clover-;clover-17;build-clover.sh;The-Clover-Project/manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    # Source dan sesi sama dengan EvoX biasa; sync di sini memindah source ke kernel 6.6,
    # sync lewat "Evolution X" biasa (kernel 1) mengembalikannya ke 5.10.
    "evox66;Evolution X + kernel Linux 6.6 kingD2N;evox-;evox-cnb;build-evox.sh;Evolution-X/manifest;^[a-z]{3}$;KERNEL66=1;user;user,userdebug;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    # Sama seperti evox66: source dan sesi RROS dipakai bersama, sync di sini pindah ke 6.6
    # (device tree rros-17.0-6.6), sync lewat RROS biasa (kernel 1) kembali ke 5.10.
    "rros66;ResurrectedRemix OS + kernel Linux 6.6 kingD2N;rros-;rros-17.0;build-rros.sh;ResurrectedRemixOS/manifest;^rr-[0-9]+\.[0-9]+$;KERNEL66=1;user;user,userdebug;1;1=GApps,0=Vanilla"
    # ROM tambahan 24/12/2026 (device tree dari basis crdroid-17.0, belum pernah dibuild)
    "voltage;VoltageOS;voltage-;voltage-17;build-voltage.sh;VoltageOS/manifest;^[0-9]+(\.[0-9]+)?$;;user;user,userdebug;;=Vanilla saja (VoltageOS tanpa GApps)"
    "mist;Mist OS;mist-;mist-17.0;build-mist.sh;Project-Mist-OS/manifest;^[0-9]+\.[0-9]+$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    "lmodroid;LMODroid;lmodroid-;lmodroid-17;build-lmodroid.sh;;;;user;user,userdebug;;=Vanilla saja (LMODroid tanpa GApps)"
    "superior;SuperiorOS;superior-;superior-17.0;build-superior.sh;SuperiorOS/manifest;^[0-9]+\.[0-9]+$;;user;user,userdebug;1;1=GApps,0=Vanilla"
    # Lunaris memakai JamesDSP sejak 21/12/2026 (Dolby DAP crash di Lunaris A16). Cadangan (tidak
    # tampil di daftar, source dan sesi sama dengan Lunaris): sync di sini memasang Dolby lagi.
    # Sync lewat Lunaris biasa kembali ke JamesDSP.
    "lunarisdolby;Lunaris + Dolby A17;lunaris-;lunaris-16.2;build-lunaris.sh;Lunaris-AOSP/android;^[0-9]+(\.[0-9]+)?$;DOLBY=1;userdebug;user,userdebug,both;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
    "lunarisghosuto;Lunaris + Dolby Ghosuto 16 (lama);lunaris-;lunaris-16.2;build-lunaris.sh;Lunaris-AOSP/android;^[0-9]+(\.[0-9]+)?$;DOLBY=1 DOLBY_A17=0;userdebug;user,userdebug,both;1;1=GApps,0=Vanilla,both=GApps + Vanilla"
)
ALIASES="mix=mixos mix-os=mixos lunarisa17=lunarisdolby lunaris17=lunarisdolby lunarisa=lunarisdolby dolbya17=lunarisdolby lunarisjdsp=lunaris jamesdsp=lunaris lunarisghost=lunarisghosuto ghosuto=lunarisghosuto evox6=evox66 evox6.6=evox66 k66=evox66 kernel66=evox66 rros6=rros66 rros6.6=rros66 rr66=rros66 rr6=rros66 rr=rros resurrected=rros remix=rros resurrectedremix=rros crdroidandroid=crdroid cr=crdroid lineage=los24 los=los24 pixel=pixelos alphadroid=alpha infinityx=infinity uwuaosp=uwu derp=derpfest derpfestaosp=derpfest cloverproject=clover theclover=clover ttd=los24 tandatangan=los24 lineagettd=los24 los24sign=los24 signed=los24 los24ttd=los24 voltageos=voltage vos=voltage mistos=mist lmo=lmodroid superioros=superior"
# Branch device tree yang dilewati (source resmi privat / belum bisa dibuild)
BLOCKED=" alpha-17.0 evox-cnb-6.6 rros-17.0-6.6 "   # *-6.6 = device tree kernel 6.6 (dipakai lewat KERNEL66=1 / menu evox66, rros66)
ACTIONS=(
    "|sync + build (dari awal)"
    "build|build saja (lanjut build sebelumnya)"
    "status|lihat progres build yang sedang jalan"
    "sync|sync source saja"
    "upload|upload ulang hasil ke GoFile"
    "clean|hapus hasil build lama (out/)"
    "bersih|hapus source ROM LAIN (ROM pilihan tetap aman, ada konfirmasi YA)"
    "layar|lihat layar build langsung (keluar tanpa menghentikan: Ctrl+B lalu D)"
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

# Branch device tree terbaru untuk satu ROM: versi tertinggi berawalan <awalan>, selain BLOCKED.
rom_branch() {  # rom_branch <awalan> <cadangan> <daftar branch>
    local b
    b=$(grep "^$1" <<<"$3" | while read -r x; do
            [[ "$BLOCKED" == *" $x "* ]] && continue
            k=$(verkey "${x#"$1"}") && echo "$k $x"
        done | sort | tail -n 1 | cut -d' ' -f2)
    echo "${b:-$2}"
}

# Folder source ROM di server (sama dengan SRC bawaan script build-<rom>.sh)
rom_srcdir() {
    case "$1" in
        evox66) echo evox ;;        # EvoX 5.10 dan 6.6 memakai source yang sama
        rros66) echo rros ;;        # RROS 5.10 dan 6.6 memakai source yang sama
        lunarisdolby|lunarisghosuto) echo lunaris ;; # Lunaris JamesDSP/Dolby memakai source yang sama
        penguin) echo aospa ;;      # PenguinOS dibuild dari source AOSPA
        *) echo "$1" ;;
    esac
}

# ---------------------------------------------------------------- catatan perbaikan
# Judul commit terbaru di GitHub = catatan fitur/perbaikan. Setiap baris diberi tanda
# ✓ (sudah ada di source server) atau ● (belum: ikut setelah sync + build).
CATATAN_N=5
# git tanpa pertanyaan login (repo publik), dengan batas waktu
cgit() { GIT_TERMINAL_PROMPT=0 timeout 120 git "$@"; }

# Ambil riwayat ringan (tanpa isi file) ke folder <tujuan>.
catatan_clone() {   # catatan_clone <repo> <tujuan> <kedalaman> [branch]
    if [ -n "${4:-}" ]; then
        cgit clone -q --bare --filter=blob:none --depth "$3" --single-branch -b "$4" "$GH/kingD2N/$1" "$2"
    else
        cgit clone -q --bare --filter=blob:none --depth "$3" --no-single-branch "$GH/kingD2N/$1" "$2"
    fi >/dev/null 2>&1
}

# Daftar perbaikan: "hash<TAB>tanggal<TAB>judul" per baris. Commit batas riwayat dangkal
# (file "shallow") dibuang: di log per folder ia tampak seperti mengubah semua file.
catatan_log() {     # catatan_log <git dir> <ref> [path git...]
    local g="$1" r="$2"
    shift 2
    git -C "$g" log --format='%H%x09%ad%x09%s' --date=short "$r" -- "$@" 2>/dev/null \
        | { if [ -s "$g/shallow" ]; then grep -v -F -f "$g/shallow"; else cat; fi; } \
        | head -n "$CATATAN_N"
}

# Commit device tree di source server. repo sync memakai --depth=1, jadi riwayatnya tidak
# ada di server: status dihitung dengan riwayat dari GitHub.
catatan_lokal() {   # catatan_lokal <folder source>
    git -C "$HOME/$1/device/xiaomi/ingres" rev-parse -q --verify HEAD 2>/dev/null
}

# Perbaikan sudah ada di source server = perbaikan itu leluhur (atau sama dengan) commit server.
catatan_ada() {     # catatan_ada <git dir GitHub> <commit server> <hash perbaikan>
    [ -n "$2" ] && git -C "$1" merge-base --is-ancestor "$3" "$2" 2>/dev/null
}

# Jumlah perbaikan di <log> yang belum ada di source server.
catatan_belum() {   # catatan_belum <git dir GitHub> <commit server> <log>
    local h n=0
    while IFS=$'\t' read -r h _; do
        [ -n "$h" ] && ! catatan_ada "$1" "$2" "$h" && n=$((n + 1))
    done <<<"$3"
    echo "$n"
}

# Saran untuk source server yang belum terbaru, sesuai aksi yang sedang dipilih
# (CATATAN_AKSI: kosong = sync + build, sync, build, status; tidak diset = menu catatan).
catatan_saran() {
    if [ "${CATATAN_AKSI+x}" = x ]; then
        case "$CATATAN_AKSI" in
            ""|sync) echo "ikut dimuat oleh sync ini."; return ;;
            build) echo "build saja tidak memuatnya, pilih 1) sync + build."; return ;;
        esac
    fi
    echo "pilih sync + build."
}

# Tampilkan daftar perbaikan + status source server.
catatan_tampil() {  # catatan_tampil <judul> <folder source> <git dir GitHub> <log>
    local lok belum=0 h t s tanda
    lok=$(catatan_lokal "$2")
    echo "${c_in}== Perbaikan terbaru: $1 ==${c_0}"
    while IFS=$'\t' read -r h t s; do
        [ -n "$h" ] || continue
        if [ -z "$lok" ]; then tanda="  "
        elif catatan_ada "$3" "$lok" "$h"; then tanda="${c_ok}✓${c_0} "
        else tanda="${c_wr}●${c_0} "; belum=$((belum + 1)); fi
        [ ${#s} -gt 90 ] && s="${s:0:87}..."
        printf '  %s%s  %s\n' "$tanda" "$t" "$s"
    done <<<"$4"
    if [ -z "$lok" ]; then
        info "Source belum ada di server (~/$2): semua perbaikan ikut saat sync + build."
    elif [ "$belum" = 0 ]; then
        echo "${c_ok}[OK]${c_0} Source di server (~/$2) sudah memuat semua perbaikan di atas."
    elif ! git -C "$3" cat-file -e "$lok^{commit}" 2>/dev/null; then
        echo "${c_wr}[!!]${c_0} Source di server lebih lama dari daftar ini (atau dari branch lain): $(catatan_saran)"
    else
        echo "${c_wr}[!!]${c_0} Source di server belum memuat $belum perbaikan (tanda ●): $(catatan_saran)"
    fi
}

# Catatan untuk satu ROM (dipanggil setelah ROM dipilih).
catatan_rom() {     # catatan_rom <repo> <branch> <folder source> <nama ROM> [path git...]
    local repo="$1" br="$2" dir="$3" nm="$4" t log=""
    shift 4
    t=$(mktemp -d "${TMPDIR:-/tmp}/catatan-ingres.XXXXXX") || return 0
    catatan_clone "$repo" "$t/r" 40 "$br" && log=$(catatan_log "$t/r" HEAD "$@")
    if [ -n "$log" ]; then
        catatan_tampil "$nm ($br)" "$dir" "$t/r" "$log"
    else
        echo "${c_wr}[!!]${c_0} Catatan perbaikan $nm tidak bisa diambil dari GitHub (dilewati)."
    fi
    rm -rf "$t"
    parts_ringkas "$dir"
}

# Ringkasan semua ROM + repo yang dipakai bersama (menu p / perintah "catatan").
catatan_semua() {
    local t r key name prefix fallback b dir log h tg s n g lok heads_dev ada spec repo br label
    t=$(mktemp -d "${TMPDIR:-/tmp}/catatan-ingres.XXXXXX") || die "Tidak bisa membuat folder sementara"
    info "Mengambil catatan perbaikan dari GitHub..."
    catatan_clone "$DEV" "$t/dev" 20 || { rm -rf "$t"; die "Gagal mengambil catatan dari GitHub, coba lagi sebentar"; }
    catatan_clone Device_ingres_aospa "$t/aospa" 40 main || true
    heads_dev=$(git -C "$t/dev" for-each-ref --format='%(refname:short)' refs/heads)
    echo "${c_in}== Catatan perbaikan per ROM ==${c_0}  (✓ source server terbaru, ● ada perbaikan baru: sync + build)"
    for r in "${ROMS[@]}"; do
        IFS=';' read -r key name prefix fallback _ <<<"$r"
        dir=$(rom_srcdir "$key")
        if [ -n "$prefix" ]; then
            b=$(rom_branch "$prefix" "$fallback" "$heads_dev")
            [ "$key" = evox66 ] && b=evox-cnb-6.6
            [ "$key" = rros66 ] && b=rros-17.0-6.6
            g="$t/dev"; log=$(catatan_log "$g" "refs/heads/$b")
        else
            g="$t/aospa"; log=$(catatan_log "$g" HEAD . ':(exclude)termius')
        fi
        [ -n "$log" ] || { printf '  %-9s %s\n' "$key" "(catatan tidak terbaca)"; continue; }
        IFS=$'\t' read -r h tg s <<<"$(head -n 1 <<<"$log")"
        [ ${#s} -gt 70 ] && s="${s:0:67}..."
        lok=$(catatan_lokal "$dir")
        if [ -z "$lok" ]; then
            ada="  (source belum ada)"
        else
            n=$(catatan_belum "$g" "$lok" "$log")
            if [ "$n" = 0 ]; then ada="${c_ok}✓${c_0}"; else ada="${c_wr}● $n baru${c_0}"; fi
        fi
        printf '  %-9s %s  %s  %s\n' "$key" "$tg" "$s" "$ada"
    done
    echo "${c_in}== Perbaikan bersama (dipakai banyak ROM) ==${c_0}"
    for spec in "Ingres_device_xiaomi_sm8450-common;lineage-24.0;Device common A17" \
                "LED_ingres_for_Notifikasi_system;addons;Paket tambahan (addons)" \
                "Ingres_Parts;main;Ingres Parts"; do
        IFS=';' read -r repo br label <<<"$spec"
        if catatan_clone "$repo" "$t/$repo" 3 "$br"; then
            echo "  $label:"
            git -C "$t/$repo" log -n 3 --format='%ad  %s' --date=short HEAD 2>/dev/null \
                | cut -c1-100 | sed 's/^/     /'
        else
            echo "  $label: (tidak terbaca)"
        fi
    done
    rm -rf "$t"
    echo "Detail per ROM: pilih ROM-nya di menu (5 perbaikan terakhir + status source server)."
    echo "Ingres Parts di semua source server: menu ip (cek & perbarui tanpa sync penuh)."
}

# ---------------------------------------------------------------- Ingres Parts semua source
# Semua ROM mengambil Ingres Parts (packages/apps/IngresParts, branch main) dan paket addons
# (vendor/ingres/addons, branch addons) lewat local manifest. Menu ip memperbarui keduanya di
# setiap source ROM di server tanpa sync penuh; source yang sedang dibuild/sync dilewati.
# Hasilnya masuk ROM pada build berikutnya (cukup "build saja").
PARTS=(
    "packages/apps/IngresParts;Ingres_Parts;main;Ingres Parts"
    "vendor/ingres/addons;LED_ingres_for_Notifikasi_system;addons;addons"
)

# Commit terbaru branch <branch> di GitHub kingD2N/<repo>.
parts_remote() {    # parts_remote <repo> <branch>
    cgit ls-remote "$GH/kingD2N/$1" "refs/heads/$2" 2>/dev/null | cut -c1-40
}

# Commit project <path> di source <folder> (kosong kalau project belum ada).
parts_lokal() {     # parts_lokal <folder source> <path>
    [ -e "$1/$2/.git" ] || return 0
    git -C "$1/$2" rev-parse -q --verify HEAD 2>/dev/null
}

# Source sedang dipakai? Skrip build ROM itu jalan, atau proses build/sync (soong, ninja,
# java, repo) yang folder kerjanya ada di dalam source itu.
parts_sibuk() {     # parts_sibuk <folder source> <skrip build...>
    local d="$1" s p c u
    u=$(id -u)
    shift
    for s in "$@"; do
        pgrep -u "$u" -f "^bash [^ ]*${s//./\\.}( |\$)" >/dev/null 2>&1 && return 0
    done
    for p in $(pgrep -u "$u" -x 'soong_ui|soong_build|ninja|java|python3?|repo' 2>/dev/null); do
        c=$(readlink "/proc/$p/cwd" 2>/dev/null) || continue
        case "$c/" in "$d"/*) return 0 ;; esac
    done
    return 1
}

# Satu baris status Ingres Parts di source satu ROM (bagian catatan per ROM).
parts_ringkas() {   # parts_ringkas <folder source>
    local d="$HOME/$1" lok rem
    lok=$(parts_lokal "$d" packages/apps/IngresParts)
    [ -n "$lok" ] || return 0
    rem=$(parts_remote Ingres_Parts main)
    [ -n "$rem" ] || return 0
    if [ "$lok" = "$rem" ]; then
        echo "  ${c_ok}✓${c_0} Ingres Parts di source server sudah terbaru (${rem:0:7})"
    else
        case "${CATATAN_AKSI-x}" in
            ""|sync) echo "  ${c_wr}●${c_0} Ingres Parts di source server ${lok:0:7}, terbaru ${rem:0:7}: ikut diperbarui oleh sync ini" ;;
            *) echo "  ${c_wr}●${c_0} Ingres Parts di source server ${lok:0:7}, terbaru ${rem:0:7}: menu ip (cepat) atau sync + build" ;;
        esac
    fi
}

# Cek & perbarui Ingres Parts + addons di semua source ROM di server (menu ip / perintah "parts").
#   parts      tampilkan status, lalu tanya sebelum memperbarui
#   parts cek  status saja
#   parts ya   perbarui tanpa bertanya
parts_semua() {     # parts_semua [cek|ya]
    local mode="${1:-}" t r key sname dir d spec path repo br label lok line old miss sb a ok
    local dirs=() perlu=() kosong="" belum="" tunda=""
    local -A skrip=() rem=()
    for r in "${ROMS[@]}"; do
        IFS=';' read -r key _ _ _ sname _ <<<"$r"
        dir=$(rom_srcdir "$key")
        [[ " ${dirs[*]} " == *" $dir "* ]] || dirs+=("$dir")
        [[ " ${skrip[$dir]:-} " == *" $sname "* ]] || skrip[$dir]="${skrip[$dir]:-} $sname"
    done

    t=$(mktemp -d "${TMPDIR:-/tmp}/parts-ingres.XXXXXX") || die "Tidak bisa membuat folder sementara"
    info "Mengambil versi terbaru Ingres Parts dan addons dari GitHub..."
    echo "${c_in}== Terbaru di GitHub ==${c_0}"
    for spec in "${PARTS[@]}"; do
        IFS=';' read -r path repo br label <<<"$spec"
        catatan_clone "$repo" "$t/$repo" 1 "$br" || { rm -rf "$t"; die "Gagal membaca $label dari GitHub, coba lagi sebentar"; }
        rem[$path]=$(git -C "$t/$repo" rev-parse -q --verify HEAD 2>/dev/null)
        [ -n "${rem[$path]}" ] || { rm -rf "$t"; die "Gagal membaca $label dari GitHub, coba lagi sebentar"; }
        printf '  %-13s %s\n' "$label" "$(git -C "$t/$repo" log -1 --format='%h  %ad  %s' --date=short HEAD | cut -c1-80)"
    done
    rm -rf "$t"

    echo "${c_in}== Ingres Parts di source ROM server ==${c_0}  (✓ terbaru, ● versi lama, – belum ada)"
    echo "  (evox = EvoX 5.10 & 6.6, rros = RROS 5.10 & 6.6, aospa = AOSPA & PenguinOS)"
    for dir in "${dirs[@]}"; do
        d="$HOME/$dir"
        [ -d "$d/.repo" ] || { kosong="$kosong $dir"; continue; }
        line=""; old=0; miss=0
        for spec in "${PARTS[@]}"; do
            IFS=';' read -r path repo br label <<<"$spec"
            lok=$(parts_lokal "$d" "$path")
            if [ -z "$lok" ]; then
                line="$line  $label –"; miss=1
            elif [ "$lok" = "${rem[$path]}" ]; then
                line="$line  $label ${c_ok}✓${c_0}"
            else
                line="$line  $label ${c_wr}●${c_0} $(git -C "$d/$path" log -1 --format='%h %ad' --date=format:'%d/%m' 2>/dev/null)"
                old=1
            fi
        done
        sb=""
        # shellcheck disable=SC2086
        parts_sibuk "$d" ${skrip[$dir]} && sb="  ${c_wr}[sedang build/sync: dilewati]${c_0}"
        printf '  %-9s%s%s\n' "$dir" "$line" "$sb"
        [ "$miss" = 1 ] && belum="$belum $dir"
        if [ "$old" = 1 ]; then
            if [ -z "$sb" ]; then perlu+=("$dir"); else tunda="$tunda $dir"; fi
        fi
    done
    [ -n "$kosong" ] && echo "  Belum ada source:$kosong"
    [ -n "$belum" ] && echo "${c_wr}[!!]${c_0} Ingres Parts/addons belum ada di:$belum → pilih ROM itu → 1) sync + build"
    [ -n "$tunda" ] && echo "${c_wr}[!!]${c_0} Sedang build/sync:$tunda → jalankan menu ip lagi setelah selesai"
    if [ ${#perlu[@]} -eq 0 ]; then
        [ -n "$tunda" ] || echo "${c_ok}[OK]${c_0} Semua source yang ada sudah memakai Ingres Parts terbaru."
        return 0
    fi
    [ "$mode" = cek ] && { info "Perbarui: menu ip (atau perintah: parts)"; return 0; }
    [ "${MENU_DRY:-0}" = 1 ] && { echo "DRY: perbarui Ingres Parts di ${perlu[*]}"; return 0; }
    if [ "$mode" != ya ]; then
        read -rp "Perbarui Ingres Parts di ${#perlu[@]} source (${perlu[*]}) sekarang? [Y/n] " a
        case "$a" in n|N) info "Dibatalkan."; return 0 ;; esac
    fi

    for dir in "${perlu[@]}"; do
        d="$HOME/$dir"
        # shellcheck disable=SC2086
        if parts_sibuk "$d" ${skrip[$dir]}; then
            echo "  $dir: build/sync baru saja mulai, dilewati"; continue
        fi
        ok=1
        for spec in "${PARTS[@]}"; do
            IFS=';' read -r path repo br label <<<"$spec"
            lok=$(parts_lokal "$d" "$path")
            [ -n "$lok" ] && [ "$lok" != "${rem[$path]}" ] || continue
            # project repo selalu "detached": ambil branch dari GitHub lalu pindah ke commit-nya.
            # repo sync berikutnya tetap normal (commit ini sama dengan revisi manifest).
            if cgit -C "$d/$path" fetch -q --no-tags "$GH/kingD2N/$repo" "refs/heads/$br" \
                && git -C "$d/$path" checkout -q --detach FETCH_HEAD 2>/dev/null; then
                :
            else
                ok=0
            fi
        done
        lok=$(parts_lokal "$d" packages/apps/IngresParts)
        if [ "$ok" = 1 ]; then
            echo "  ${c_ok}✓${c_0} $dir: Ingres Parts ${lok:0:7}"
        else
            echo "  ${c_er}✗${c_0} $dir: gagal diperbarui (perubahan lokal / jaringan). Pakai sync + build untuk ROM ini."
        fi
    done
    info "Ingres Parts baru masuk ROM pada build berikutnya: pilih ROM → 2) build saja (atau 1) sync + build)."
}

find_rom() {
    local r k="$1" a
    for a in $ALIASES; do [ "${a%%=*}" = "$k" ] && k="${a#*=}"; done
    for r in "${ROMS[@]}"; do
        [ "${r%%;*}" = "$k" ] && { echo "$r"; return 0; }
    done
    return 1
}

# Kernel source ROM (EvoX/RROS) di server: 66 = kernel 6.6, 510 = kernel 5.10, kosong = belum ada
src_kernel() {
    local d="${SRC:-$HOME/$1}"
    [ -d "$d/.repo" ] || return 0
    if [ -d "$d/kernel/platform/kernel-6.6/vendor/xiaomi/sm8450-kernel" ]; then echo 66; else echo 510; fi
}

# Dolby di source Lunaris: a17 = Dolby ROM A17 (packages/apps/DolbyUI), ghosuto = Dolby Ghosuto 16,
# kosong = source belum ada
src_dolby() {
    local d="${SRC:-$HOME/$1}"
    [ -d "$d/.repo" ] || return 0
    if [ -d "$d/packages/apps/DolbyUI/LunarisDolby" ]; then echo a17
    elif [ -d "$d/hardware/dolby" ]; then echo ghosuto
    else echo jamesdsp; fi
}
dolby_label() { case "$1" in a17) echo "Dolby A17" ;; ghosuto) echo "Dolby Ghosuto" ;; jamesdsp) echo "JamesDSP" ;; esac; }

# ROM yang tidak tampil di daftar bernomor (tetap bisa dipakai langsung lewat namanya)
HIDDEN=" lunarisdolby lunarisghosuto "

pick_rom() {
    local i=1 j r n k vis=() rkey ldol
    local -A ksrc=()
    ksrc[evox]=$(src_kernel evox); ksrc[rros]=$(src_kernel rros)
    ldol=$(src_dolby lunaris)
    echo "${c_in}== Pilih ROM ==${c_0}  (semua ROM ditandatangani kingD2N)" >&2
    for j in "${!ROMS[@]}"; do
        r="${ROMS[$j]}"
        [[ "$HIDDEN" == *" ${r%%;*} "* ]] && continue
        vis+=("$j")
        n="${r#*;}"; printf '  %2d) %s' $i "${n%%;*}" >&2
        rkey="${r%%;*}"
        case "$rkey" in
            evox|rros)
                k="${ksrc[$rkey]}"
                case "$k" in
                    66)  printf '  [source: kernel 6.6]' >&2 ;;
                    510) printf '  [source: kernel 5.10]' >&2 ;;
                esac
                printf '  (kernel 5.10 / 6.6 dipilih setelah ini)' >&2 ;;
            evox66|rros66)
                [ "${ksrc[${rkey%66}]}" = 66 ] && printf '  [source: kernel 6.6]' >&2 ;;
            lunaris|lunarisdolby|lunarisghosuto)
                [ -n "$ldol" ] && printf '  [source: %s]' "$(dolby_label "$ldol")" >&2 ;;
        esac
        echo >&2
        i=$((i + 1))
    done
    echo "${c_in}== Server ==${c_0}" >&2
    echo "   0) Lihat semua build yang sedang berjalan" >&2
    echo "   l) Lihat layar build langsung (keluar tanpa menghentikan: Ctrl+B lalu D)" >&2
    echo "   k) Kunci tanda tangan: cek / backup / pulihkan" >&2
    echo "   d) Ruang disk & folder ROM di server" >&2
    echo "   v) Cek versi kernel hasil build ROM" >&2
    echo "   p) Catatan perbaikan semua ROM (GitHub vs source di server)" >&2
    echo "  ip) Ingres Parts: cek & perbarui di semua source ROM (tanpa sync penuh)" >&2
    echo "${c_in}== Kernel ==${c_0}" >&2
    echo "  km) Build kernel MIX OS + root (kernel bawaan MIX OS + KernelSU & fitur)" >&2
    echo "  kl) Build kernel LineageOS 24 A17 LTS (kernel ROM terbaru + KernelSU & fitur seperti MIX)" >&2
    echo "  k6) Build kernel Linux 6.6 + root (untuk ROM 6.6: EvoX 6.6 / RROS 6.6, fitur seperti MIX)" >&2
    echo "  kr) Build kernel (Melt / LineageOS 24 / Stock HyperOS / Avalon)" >&2
    echo "${c_in}== Recovery ==${c_0}" >&2
    echo "  tw) Build TWRP (Recovery Project™, twrp-12.1)" >&2
    echo "  of) Build OrangeFox (fox_12.1 / fox_16.0 / fox_14.1)" >&2
    read -rp "Nomor ROM / huruf: " n
    case "$n" in
        0) echo status; return 0 ;;
        l|L) echo layar; return 0 ;;
        km|KM) echo kernel-mixos; return 0 ;;
        kl|KL|lts) echo kernel-lts; return 0 ;;
        k6|K6) echo kernel-66; return 0 ;;
        kr|KR|kernel) echo kernel; return 0 ;;
        tw|TW|twrp) echo twrp; return 0 ;;
        of|OF|ofox|orangefox) echo ofox; return 0 ;;
        k|K) echo tools:kunci; return 0 ;;
        d|D) echo tools:disk; return 0 ;;
        v|V) echo kcek; return 0 ;;
        p|P) echo catatan; return 0 ;;
        ip|IP|Ip|parts) echo parts; return 0 ;;
    esac
    [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#vis[@]} ] || die "Pilihan ROM tidak ada"
    echo "${ROMS[${vis[$((n - 1))]}]}"
}

pick_action() {
    local i=1 a n acts=("${ACTIONS[@]}")
    # EvoX: perintah tambahan cek source kernel 6.6
    case "${1:-}" in evox|evox66|rros|rros66) acts+=("cek66|cek source kernel 6.6 (commit di server vs GitHub + fstab)") ;; esac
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
    curl -fsSL -o "$f.new" "$(raw_segar "$OFOX_URL")" || die "Gagal unduh script OrangeFox, coba lagi sebentar"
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
# URL raw yang dikunci ke commit terbaru branch-nya. raw.githubusercontent menyimpan cache
# ±5 menit per nama branch (tanda ?waktu tidak menolong), jadi script yang baru di-push bisa
# terunduh versi lama. Commit dibaca lewat git ls-remote (tanpa cache); gagal = URL branch biasa.
raw_segar() {   # raw_segar <URL $RAW/<repo>/<branch>/<berkas>>
    local url="$1" rest repo br file sha
    rest=${url#"$RAW"/}
    if [ "$rest" = "$url" ]; then echo "$url"; return; fi
    repo=${rest%%/*}; rest=${rest#*/}
    br=${rest%%/*}; file=${rest#*/}
    sha=$(cgit ls-remote "$GH/kingD2N/$repo" "refs/heads/$br" 2>/dev/null | cut -c1-40)
    if [ ${#sha} = 40 ]; then echo "$RAW/$repo/$sha/$file"; else echo "$url?$(date +%s)"; fi
}
rrun() {
    local u="$1" s
    shift
    s=$(curl -fsSL "$(raw_segar "$u")") && [ -n "$s" ] || die "Gagal unduh ${u##*/}, coba lagi sebentar"
    exec bash <(printf '%s\n' "$s") "$@"
}
# Lihat layar build yang sedang jalan (tmux attach / screen -x). Build tetap jalan saat keluar.
layar_build() {     # layar_build [nama sesi]
    local s n i=1 kini="" daftar=() x
    sesi_siapkan
    if [ -n "${1:-}" ]; then
        sesi_ada "$1" || die "Tidak ada sesi '$1' (build tidak sedang jalan). Lihat semua build: menu 0"
        s="$1"
    else
        # sesi tempat menu ini dibuka (mis. byobu) tidak ikut didaftar
        [ "$SESI_BE" = tmux ] && [ -n "${TMUX:-}" ] && kini=$(tmux display-message -p '#S' 2>/dev/null)
        while read -r x; do
            [ -n "$x" ] && [ "$x" != "$kini" ] && daftar+=("$x")
        done < <(sesi_daftar)
        case ${#daftar[@]} in
            0) info "Tidak ada build yang sedang berjalan."; exit 0 ;;
            1) s="${daftar[0]}" ;;
            *)
                echo "${c_in}== Pilih layar build ==${c_0}"
                for x in "${daftar[@]}"; do printf '  %d) %s\n' $i "$x"; i=$((i + 1)); done
                read -rp "Nomor [1]: " n; n="${n:-1}"
                [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#daftar[@]} ] || die "Pilihan tidak ada"
                s="${daftar[$((n - 1))]}" ;;
        esac
    fi
    info "Membuka layar build '$s'. Keluar tanpa menghentikan build: $(sesi_cara_buka "$s" | sed 's/.*(keluar lagi: //; s/)$//')"
    [ "${MENU_DRY:-0}" = 1 ] && { echo "DRY: buka sesi $s"; exit 0; }
    sleep 2
    sesi_buka "$s"
}
tools() {
    curl -fsSL -o "$HOME/server-tools.sh" "$(raw_segar "$TOOLS_URL")" || die "Gagal unduh alat server, coba lagi sebentar"
    exec bash "$HOME/server-tools.sh" "$@"
}
case "${1:-}" in
    status) rrun "$STATUS_URL" ;;
    live)   rrun "$STATUS_URL" w ;;
    cek-kernel|kcek|versi) shift; rrun "$KCEK_URL" "$@" ;;
    kunci|keys|backup|pulihkan|restore|disk|cekttd|cek-ttd) tools "$@" ;;
    kernel|kr) shift; rrun "$KERNEL_URL" "$@" ;;
    kernel-mixos|kmixos|km) rrun "$KERNEL_URL" mixos ;;
    kernel-lts|klts|kl) rrun "$KERNEL_URL" lts ;;
    kernel-66|k6) rrun "$KERNEL_URL" k6 ;;
    twrp|tw) shift; rrun "$TWRP_URL" "$@" ;;
    ofox|of|orangefox) shift; ofox "$@" ;;
    catatan|perbaikan|changelog|p) catatan_semua; exit 0 ;;
    parts|ip|ingresparts|ingres-parts) shift; parts_semua "${1:-}"; exit 0 ;;
    layar|lihat|attach|l) shift; layar_build "${1:-}" ;;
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
    [ "$rom" = catatan ] && { catatan_semua; exit 0; }
    [ "$rom" = parts ] && { parts_semua; exit 0; }
    [ "$rom" = layar ] && layar_build
    [ "$rom" = kernel ] && rrun "$KERNEL_URL"
    [ "$rom" = kernel-mixos ] && rrun "$KERNEL_URL" mixos
    [ "$rom" = kernel-lts ] && rrun "$KERNEL_URL" lts
    [ "$rom" = kernel-66 ] && rrun "$KERNEL_URL" k6
    [ "$rom" = twrp ] && rrun "$TWRP_URL"
    [ "$rom" = ofox ] && ofox
    case "$rom" in tools:*) tools "${rom#tools:}" ;; esac
    action=$(pick_action "${rom%%;*}") || exit 1
    interactive=1
fi

IFS=';' read -r key name prefix fallback sname official pattern preset vdef vlist gdef glist <<<"$rom"

# EvoX / RROS lewat menu: pilih kernel 5.10 (bawaan, selalu nomor 1) atau 6.6 kingD2N.
# "Build saja" (tanpa sync) tetap memakai kernel yang ada di source, karena kernel hanya bisa
# diganti lewat sync.
if [ "${interactive:-0}" = 1 ] && { [ "$key" = evox ] || [ "$key" = rros ]; }; then
    ksrc=$(src_kernel "$key")
    case "$action" in
        ""|sync)
            echo "${c_in}== Pilih kernel $name ==${c_0}  (source sekarang: ${ksrc:+kernel }${ksrc:-belum ada})" | sed 's/kernel 510/kernel 5.10/; s/kernel 66/kernel 6.6/'
            echo "  1) Linux 5.10 (stabil)  [bawaan]"
            echo "  2) Linux 6.6 kingD2N (kernel, devicetree & modul vendor ingres)"
            d=1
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
        info "Kernel: Linux 6.6 kingD2N. Source ${name% + kernel*} dipakai bersama: sync di sini pindah ke 6.6,"
        info "        kembali ke 5.10: ${name% + kernel*} → sync + build → kernel 1)."
        info "        Commit source 6.6 & fstab dicek otomatis setelah sync dan sebelum build."
        info "Driver GPU: bawaan vendor V@0800.70 (V@0800.77 dicabut 11/12: tidak stabil di ROM;"
        info "        uji lagi: isi GPU_DRIVER=1 di Pengaturan tambahan)." ;;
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
    [ "$nk" -gt 0 ] || echo "${c_wr}[!!]${c_0} Kunci belum ada di server: pulihkan dulu lewat menu k. Tanpa kunci, penjaga kunci menolak build (kecuali SIGN_NEW=1)."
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

# Pengaturan yang ditulis di depan perintah (mis. GAPPS=0 bash <(curl ...) lunaris). Harus ikut
# diteruskan sendiri: sesi tmux yang baru tidak mewarisi environment terminal ini.
depan=""
for v in GAPPS VARIANT SIGN SIGN_NEW KEYS_DIR KEYS_BARU DECRYPT GOFILE KERNEL KERNEL_LTS KERNEL66 \
         GPU_DRIVER DOLBY DOLBY_A17 SPATIAL DAX_STOCK DV_TMAX GBOARD_STOCK APP_DPI BUBBLES CHARGE_ANIM GLASS_FX CERAH_GOOGLE SB_ROWS \
         AOD_FADE_MS PIXEL_LAUNCHER RECENTS_SCREENSHOT GOOGLE_INSTALLER GAMESPACE GAME_DASHBOARD \
         INSTALLER_BLUR GLIMPSE GOOGLE_SETUP MIXOS_VERSION SRC SKIP_DISK_CHECK; do
    [ -n "${!v:-}" ] && depan="$depan $v=${!v}"
done

opts=()
for kv in $depan $preset $chosen $extra; do
    [[ "$kv" =~ ^[A-Z_][A-Z0-9_]*=[A-Za-z0-9_./~:-]*$ ]] || die "Pengaturan '$kv' tidak valid (tulis seperti GAPPS=0)"
    [[ "$kv" == *=~/* ]] && kv="${kv%%=*}=$HOME/${kv#*=~/}"
    opts+=("$kv")
done

# ---------------------------------------------- penjaga kunci tanda tangan
# Semua ROM ingres ditandatangani kunci yang sama (~/.ingres-keys) supaya update bisa di-dirty
# flash. Build dengan kunci lain (folder kunci kosong di server baru, atau kunci berganti) membuat
# HP bootloop bila di-dirty flash. Skrip build ROM juga menjaga ini (sign_guard, sebelum sync);
# di sini dicek lebih dulu supaya langsung terlihat. SIGN=0 / SIGN_NEW=1 = tidak dijaga.
kunci_jaga() {
    local kdir="$HOME/.ingres-keys" rec="$HOME/.ingres-sign-fp" kv k miss="" fp old
    for kv in "${opts[@]}"; do
        case "$kv" in
            SIGN=0|SIGN_NEW=1) return 0 ;;
            KEYS_DIR=?*) kdir="${kv#KEYS_DIR=}" ;;
        esac
    done
    for k in releasekey platform shared media networkstack; do
        { [ -s "$kdir/$k.pk8" ] && [ -s "$kdir/$k.x509.pem" ]; } || miss="$miss $k"
    done
    if [ -n "$miss" ]; then
        echo "${c_er}[GAGAL]${c_0} Penjaga kunci: kunci tanda tangan tidak ada di $kdir (hilang:$miss)." >&2
        echo "   Build dengan kunci baru TIDAK bisa di-dirty flash di atas build lama (bootloop)." >&2
        echo "   Pulihkan folder kunci dari backup lewat menu k, lalu ulangi." >&2
        echo "   Sengaja kunci baru (pengguna wajib clean flash): isi SIGN_NEW=1 di Pengaturan tambahan." >&2
        exit 1
    fi
    fp=$(openssl x509 -in "$kdir/platform.x509.pem" -noout -fingerprint -sha256 2>/dev/null | sed 's/.*=//')
    [ -n "$fp" ] || fp=$(sha256sum "$kdir/platform.x509.pem" 2>/dev/null | cut -d' ' -f1)
    old=$(cat "$rec" 2>/dev/null || true)
    if [ -n "$old" ] && [ -n "$fp" ] && [ "$old" != "$fp" ]; then
        echo "${c_er}[GAGAL]${c_0} Penjaga kunci: kunci platform di $kdir BERBEDA dari build sebelumnya di server ini." >&2
        echo "   sebelumnya: $old" >&2
        echo "   sekarang  : $fp" >&2
        echo "   Pulihkan kunci yang benar (menu k), atau isi SIGN_NEW=1 di Pengaturan tambahan kalau sengaja ganti kunci." >&2
        exit 1
    fi
    echo "${c_ok}[OK]${c_0} Penjaga kunci: kunci tanda tangan kingD2N ada (platform ${fp:0:23}...)${old:+, sama dengan build sebelumnya}"
}
case "${action:-}" in
    ""|build) kunci_jaga ;;
esac

# Lunaris: audio di source (JamesDSP bawaan / Dolby lewat DOLBY=1, berlaku saat sync)
case "$key" in
    lunaris|lunarisdolby|lunarisghosuto)
        ldol=$(src_dolby lunaris)
        want=jamesdsp; a17=1
        for kv in "${opts[@]}"; do
            case "$kv" in DOLBY=1) want=dolby ;; DOLBY_A17=0) a17=0 ;; esac
        done
        [ "$want" = dolby ] && { [ "$a17" = 1 ] && want=a17 || want=ghosuto; }
        case "${action:-}" in
            ""|sync)
                case "$want" in
                    jamesdsp) info "Audio: sync ini memakai JamesDSP (tanpa Dolby dan Audio Spasial, dibuka dari Ingres Parts)" ;;
                    a17)      info "Audio: sync ini memakai Dolby ROM A17 (Gurinbone sony-A17-test + DolbyUI), audio spasial stereo menyala" ;;
                    *)        info "Audio: sync ini memakai Dolby Ghosuto 16 (lama), audio spasial stereo mati" ;;
                esac
                [ -n "$ldol" ] && info "       source sekarang: $(dolby_label "$ldol")" ;;
            build)
                [ -n "$ldol" ] && info "Audio: build saja memakai yang ada di source: $(dolby_label "$ldol")"
                [ -n "$ldol" ] && [ "$ldol" != "$want" ] && info "       ganti audio: pilih sync + build" ;;
        esac ;;
esac

# ---------------------------------------------- pilih versi ROM otomatis
if [ -n "$prefix" ]; then
    devheads=$(heads "$GH/kingD2N/$DEV")
    branch=$(rom_branch "$prefix" "$fallback" "$devheads")
    path="$DEV/$branch/$sname"
    [ "$key" = mixos ] && path="$DEV/$branch/build-ingres.sh"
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

# ---------------------------------------------- catatan perbaikan ROM ini
# 5 perbaikan terakhir di GitHub + apakah source di server sudah memuatnya.
if [ "${CATATAN:-1}" != 0 ]; then
    case "${action:-}" in
        ""|build|sync|status)
            CATATAN_AKSI="${action:-}"
            if [ -n "$prefix" ]; then
                dtb="$branch"
                case " $preset " in *" KERNEL66=1 "*)    # device tree kernel 6.6
                    case "$key" in evox|evox66) dtb="evox-cnb-6.6" ;; rros|rros66) dtb="rros-17.0-6.6" ;; esac ;;
                esac
                catatan_rom "$DEV" "$dtb" "$(rom_srcdir "$key")" "$name"
            else
                # AOSPA/PenguinOS: device tree = repo ini (folder termius/ = menu server, bukan perbaikan ROM)
                catatan_rom Device_ingres_aospa main "$(rom_srcdir "$key")" "$name" . ':(exclude)termius'
            fi ;;
    esac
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
        KEYS_BARU=1|SIGN_NEW=1) keys_baru=1 ;;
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

# ---------------------------------------------- satu build per akun (aturan server)
# Skrip build ROM/recovery yang sedang jalan di akun ini, satu nama per baris. Sesi yang tinggal
# menampilkan "Selesai. Tekan Enter untuk menutup." tidak ikut terhitung.
build_jalan() {
    local p a
    for p in $(pgrep -u "$(id -u)" -f '^bash [^ ]*build[-_][A-Za-z0-9_-]+\.sh( |$)' 2>/dev/null); do
        a=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null) || continue
        case "$a" in *build-status.sh*|*".sh status"*|*".sh upload"*|"") continue ;; esac
        a=${a#bash }; a=${a%% *}
        echo "${a##*/}"
    done | sort -u
}
case "${action:-}" in
    ""|build|sync)
        # ROM yang sama di luar byobu ditangani di bawah (bisa lihat layar / hentikan).
        if [ -z "${TMUX:-}" ] && [ -z "${STY:-}" ]; then lain=$(build_jalan | grep -vxF "$sname")
        else lain=$(build_jalan); fi
        if [ -n "$lain" ]; then
            echo "${c_wr}[!!]${c_0} Masih ada build/sync yang jalan di akun ini: $(echo $lain)"
            echo "       Server hanya mengizinkan satu build per akun. Tunggu selesai, atau lihat layarnya: menu l"
            if [ "${interactive:-0}" = 1 ] && [ "${MENU_DRY:-0}" != 1 ]; then
                read -rp "Ketik LANJUT hanya kalau yakin build itu sudah tidak jalan, Enter untuk batal: " a
                [ "$a" = LANJUT ] || die "Dibatalkan, build yang berjalan tidak diganggu."
            else
                die "$name tidak dimulai, build yang berjalan tidak diganggu."
            fi
        fi ;;
esac

# MIX OS: repo private-nya diambil dulu (login GitHub hanya sekali per server).
if [ "$key" = mixos ] && [ "${MENU_DRY:-0}" != 1 ]; then
    if [ "${action:-}" = status ]; then
        [ -f "$HOME/.mixos/mixos.sh" ] || { info "MIX OS belum pernah dibuild di server ini."; exit 0; }
    elif [ "${action:-}" != layar ]; then
        s=$(curl -fsSL "$(raw_segar "$RAW/Device_ingres_aospa/main/termius/mixos.sh")") && [ -n "$s" ] || die "Gagal unduh mixos.sh, coba lagi sebentar"
        bash <(printf '%s\n' "$s") siap || die "Repo MIX OS belum bisa diambil. Kirim screenshot layar ini."
    fi
fi

echo "${c_in}[..]${c_0} Unduh script terbaru: $name"
curl -fsSL -o "$script.new" "$(raw_segar "$RAW/$path")" || die "Gagal unduh $RAW/$path"
bash -n "$script.new" || die "Script yang diunduh rusak, coba lagi"
mv -f "$script.new" "$script"

echo "${c_ok}[OK]${c_0} bash $script ${action:-(sync + build)} ${args[*]:-} ${opts[*]:-}"
[ "${MENU_DRY:-0}" = 1 ] && { echo "DRY: $path ${action:-} ${args[*]:-}"; exit 0; }

# Sesi build dibuat di sini (tmux/screen, lihat sesi_siapkan). Skrip build-<rom>.sh yang jalan
# di dalam sesi langsung build tanpa membuat sesi sendiri ("byobu new-session" gaya tmux di
# skrip itu tidak jalan kalau byobu server memakai backend screen).
sess=$(sed -n 's/^SESSION="\([^"]*\)".*/\1/p' "$script" | head -n 1)
sess="${sess:-$key}"
[ "$key" = mixos ] && sess=mixos    # skrip dasarnya memakai nama sesi LineageOS
# Build benar-benar jalan = proses "bash .../build-<rom>.sh [aksi]" masih hidup. Sesi yang
# isinya tinggal "Selesai. Tekan Enter untuk menutup." bukan build aktif.
build_hidup() { pgrep -u "$(id -u)" -f "^bash [^ ]*$(basename "$script" | sed 's/\./\\./g')( |\$)" >/dev/null 2>&1; }
if [ "${action:-}" = status ]; then
    env "${opts[@]+"${opts[@]}"}" bash "$script" status "${args[@]}" | grep -v 'sesi byobu'
    if sesi_ada "$sess" && build_hidup; then echo "Sesi '$sess' masih berjalan. Lihat layar: menu l (atau $(sesi_cara_buka "$sess"))"
    elif sesi_ada "$sess"; then echo "Sesi '$sess' ada, tapi build-nya sudah selesai/berhenti. Lihat layar: $(sesi_cara_buka "$sess")"
    else echo "Tidak ada sesi '$sess' (build tidak sedang jalan)."; fi
    exit 0
fi
[ "${action:-}" = layar ] && layar_build "$sess"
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
            case "${action:-}" in
                sync) kerja=Sync ;;
                upload) kerja=Upload ;;
                *) kerja=Build ;;
            esac
            echo "${c_ok}[OK]${c_0} $kerja berjalan di sesi '$sess' ($SESI_BE, aman kalau Termius ditutup)."
            echo "   Lihat layarnya    : menu l (atau $(sesi_cara_buka "$sess"))"
            echo "   Cek progres saja  : menu ROM ini → 3) lihat progres"
            echo "   Kalau layar menampilkan \"Selesai. Tekan Enter untuk menutup.\", $kerja sudah selesai."
            if [ "${interactive:-0}" = 1 ] && [ "${MENU_DRY:-0}" != 1 ]; then
                read -rp "Buka layar $(echo "$kerja" | tr '[:upper:]' '[:lower:]') sekarang? [Y/n] " a
                case "$a" in n|N) ;; *) layar_build "$sess" ;; esac
            fi
            exit 0
        fi ;;
esac
if [ ${#opts[@]} -gt 0 ]; then
    exec env "${opts[@]}" bash "$script" ${action:+"$action"} "${args[@]}"
else
    exec bash "$script" ${action:+"$action"} "${args[@]}"
fi
