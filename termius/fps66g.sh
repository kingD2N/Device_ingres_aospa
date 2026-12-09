#!/system/bin/sh
# Recents patah-patah di EvoX 6.6: apakah refresh rate layar turun (120 -> 60 Hz)
# di saat yang salah? Rekam waktu di tiap refresh rate, pergantian mode panel (dmesg),
# vote refresh rate (DisplayModeDirector) dan jank per refresh rate selama uji Recents.
# Dijalankan di HP sebagai root (terminal MT Manager, setelah su), lagu boleh tetap diputar:
#   sh /sdcard/Download/fps66g.sh
# Hasil: /sdcard/Download/fps66g.txt

O=/sdcard/Download/fps66g.txt

# perintah binder (settings/dumpsys/cmd) gagal kalau stdout langsung file di /sdcard
c() { "$@" </dev/null 2>&1 | cat; }

U0=$(cut -d' ' -f1 /proc/uptime)
dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1
dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null 2>&1
for p in com.android.launcher3 com.android.systemui; do dumpsys gfxinfo $p reset >/dev/null 2>&1; done

echo "Uji 25 detik dimulai. Kembali ke layar utama, lalu ulangi beberapa kali:"
echo "  geser ke atas dan tahan -> Recents, geser kartu kiri-kanan, kembali ke layar utama."
echo "Diam sebentar (1-2 detik) di layar utama di antara percobaan."
i=0
SAMPLES=""
while [ $i -lt 25 ]; do
    m=$(c dumpsys SurfaceFlinger --displays | grep -m1 -oE "activeMode=\{[^}]*vsyncRate=[0-9.]+ Hz" | grep -oE "[0-9.]+ Hz$")
    [ -n "$m" ] || m=$(c dumpsys SurfaceFlinger | grep -m1 -oE "activeMode=\{[^}]*vsyncRate=[0-9.]+ Hz" | grep -oE "[0-9.]+ Hz$")
    SAMPLES="$SAMPLES t=$i:${m:-?}"
    sleep 1
    i=$((i + 1))
done

{
echo "== build: $(getprop ro.build.date) / kernel $(uname -r)"
echo "blur: $(c wm disable-blur | tr '\n' ' ')"
echo "island: $(c settings get system status_bar_show_dynamic_island) bilah dinamis: $(c settings get secure ax_dynamic_bar_enabled)"
echo "== setelan refresh rate"
for k in peak_refresh_rate min_refresh_rate; do echo "system $k=$(c settings get system $k)"; done
c settings list system | grep -iE "refresh|frame_rate|fps" | sort
c settings list secure | grep -iE "refresh|frame_rate|fps" | sort
c settings list global | grep -iE "refresh|frame_rate|fps" | sort
getprop | grep -E "surface_flinger|debug\.sf\.(set_idle|frame_rate|use_phase)" | sort

echo "== mode layar (SurfaceFlinger)"
c dumpsys SurfaceFlinger --displays | grep -E "activeMode|vsyncRate|renderFrameRate|refreshRate" | head -12

echo "== refresh rate tiap detik selama uji"
echo "$SAMPLES" | tr ' ' '\n' | grep -v '^$'

echo "== pergantian mode panel selama uji (dmesg)"
dmesg 2>/dev/null | sed -n 's/^\[ *\([0-9][0-9]*\.[0-9]*\)\].*/\1 &/p' | awk -v t0="$U0" '$1+0 >= t0+0' \
    | cut -d' ' -f2- | grep -E "dsi_display_set_mode|fps change" | tail -60

echo "== vote refresh rate (DisplayModeDirector)"
c dumpsys display | sed -n '/DisplayModeDirector/,/^  [A-Z][A-Za-z]*:$/p' | grep -vE "^\s*$" | head -90

echo "== timestats global (waktu per refresh rate + jank per refresh rate)"
c dumpsys SurfaceFlinger --timestats -dump -maxlayers 0 \
    | grep -E "^(totalFrames|missedFrames|clientCompositionFrames|refreshRateSwitches|displayOnTime|[0-9]+fps =|displayRefreshRate|renderRate|totalTimelineFrames|jankyFrames|sf[A-Za-z]*JankyFrames|app[A-Za-z]*JankyFrames)"
dumpsys SurfaceFlinger --timestats -disable >/dev/null 2>&1

for p in com.android.launcher3 com.android.systemui; do
    echo "== frame $p"
    c dumpsys gfxinfo $p | grep -E "Total frames|Janky frames:|50th percentile|90th percentile|99th percentile|Number Missed Vsync|Number Frame deadline missed"
done
} > "$O" 2>&1

echo "selesai: $O"
