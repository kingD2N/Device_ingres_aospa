#!/usr/bin/env bash
# Kenapa bot server menampilkan nama ROM yang salah (mis. LineageOS untuk MIX OS)?
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/kingD2N/Device_ingres_aospa/main/termius/bot-cek.sh) [folder source]
#
# Hanya membaca, tidak mengubah apa pun: aman dijalankan selagi build berjalan (buka sesi Termius kedua).
# Token dan nilai variabel tidak ditampilkan.
SRC="${1:-$HOME/mixos}"; LOG="${LOG:-$HOME/build-mixos.log}"
export GIT_OPTIONAL_LOCKS=0
sensor() { sed -E 's/[0-9]{6,}:[A-Za-z0-9_-]{20,}/<token>/g; s/(gh[a-z]_|github_pat_)[A-Za-z0-9_]+/<token>/g; s#(https?://)[^/@ ]+@#\1#g; s/((token|key|secret|pass[a-z]*|chat_?id)["'"'"']?[=: ]+)[^ ]+/\1<disembunyikan>/Ig' | cut -c1-110; }
milik() { git -C "$1" config --get-regexp '^remote\..*\.url$' 2>/dev/null | awk 'NR==1 {print $2}' | sed -E 's#.*github\.com[/:]##; s#^(https?://)?[^/@]*@##'; }
cd "$SRC" 2>/dev/null || { echo "Folder $SRC tidak ada"; exit 1; }

echo "== 1. Label MIX OS"
if [ -n "$(pgrep -u "$(id -u)" -f 'build-mixos\.sh' | head -n 1)" ]; then echo "build    : sedang berjalan"; else echo "build    : tidak berjalan (label memang sudah dilepas)"; fi
echo "manifest : $(git -C .repo/manifests config remote.origin.url 2>/dev/null | sed 's#.*github.com[/:]##')"
echo "skrip    : $(grep -c 'label_bot' "$HOME/build-mixos.sh" 2>/dev/null) penyebutan label_bot, organisasi $(sed -n 's/^MIXOS_ORG="${MIXOS_ORG-\(.*\)}"/\1/p' "$HOME/.mixos/mixos.sh" 2>/dev/null)"

echo "== 2. Nama lain yang bisa dibaca bot"
for d in .repo/manifests build/make build/soong frameworks/base vendor/lineage .repo/repo; do
    [ -e "$d" ] && printf '%-16s %s\n' "$d" "$(milik "$d")"
done
echo "manifest.xml     $(grep -hoE 'include name="[^"]+"' .repo/manifest.xml 2>/dev/null | head -n 1)"
for p in ro.product.system.name ro.lineage.version ro.mixos.version; do
    printf '%-24s %s\n' "$p" "$(grep -hs "^$p=" out/target/product/ingres/system/build.prop out/target/product/ingres/product/etc/build.prop 2>/dev/null | head -n 1 | cut -d= -f2)"
done

echo "== 3. Alat server"
echo "variabel : $(compgen -e | grep -iE 'HIVE|TELEGRAM|NOTIF|ROM_|_ROM|BASH_ENV|PRELOAD|PROMPT_COMMAND' | sort | tr '\n' ' ')"
for b in repo m mka lunch breakfast bash make python3 git; do type -a "$b" 2>/dev/null; done | awk '{print $NF}' | grep '^/' | grep -vE '^(/usr)?/s?bin/' | sort -u | head -n 6 | sed 's/^/perintah : /'
ps -u "$(id -u)" -o args= 2>/dev/null | grep -iE 'hive|notif|monitor|progress|telegram|status' | grep -vE 'bot-cek|grep |build-status|out/|prebuilts/' | sort -u | head -n 5 | sensor | sed 's/^/proses   : /'
f=$(grep -IlsiE 'serverhive|build in progress|manifests(\.git)?' /etc/profile.d/* /etc/bash.bashrc /etc/environment /usr/local/bin/* /usr/local/sbin/* /opt/*/*.sh /opt/*/*.py "$HOME"/.bashrc "$HOME"/.profile "$HOME"/.bash_profile 2>/dev/null | head -n 8)
for x in $f; do
    echo "berkas   : $x"
    grep -nIE 'remote\.origin|remote get-url|manifests|manifest\.xml|repo info|github\.com/|api\.github\.com' "$x" 2>/dev/null | head -n 5 | sensor | sed 's/^/           /'
done
[ -n "$f" ] || echo "berkas   : tidak ada yang bisa dibaca akun ini"
echo "== Selesai, tidak ada yang diubah. Kirim screenshot layar ini."
