#!/bin/bash
# Proves where a file opened from the strap lands, in a real Hyprland nested in
# a headless compositor: nothing reaches the desktop this runs from. Prints one
# line per check and exits 1 when any is wrong.
#
# Usage: tests/reader.sh      needs cage, Hyprland, foot, zathura and a Chromium browser
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$here/.." && pwd)
for t in cage Hyprland foot zathura jq magick cc; do command -v $t >/dev/null || { echo "reader.sh: needs $t" >&2; exit 2; }; done
chrome=$(command -v google-chrome-stable || command -v chromium) || { echo "reader.sh: needs Chrome or Chromium" >&2; exit 2; }
T=$(mktemp -d); trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/rt" "$T/bin" "$T/data/applications" "$T/config"; chmod 700 "$T/rt"
magick -size 400x500 xc:white "$T/one.pdf"; echo '<title>page</title>hello' >"$T/page.html"
# uwsm-app would hand the window to the real session; here it only runs it.
printf '#!/bin/sh\nshift\nexec "$@"\n' >"$T/bin/uwsm-app"
printf '#!/bin/sh\nexec %s --user-data-dir=%s --no-first-run --ozone-platform=wayland --password-store=basic --disable-gpu "$@"\n' "$chrome" "$T/profile" >"$T/bin/test-chrome"
printf '#!/bin/sh\necho "notify: $*" >>%s/notes\n' "$T" >"$T/bin/notify-send"; chmod +x "$T/bin"/*
# A screen that is never drawn has no size, so "monitors" is answered with a real
# laptop's and then an upright monitor's; every other request is the real one.
cat >"$T/bin/hyprctl" <<SH
#!/bin/sh
[ "\$1" = monitors ] && [ -s $T/monitor ] && exec cat $T/monitor
exec $(command -v hyprctl) "\$@"
SH
chmod +x "$T/bin/hyprctl"
wide='[{"width":2560,"height":1600,"scale":1.6,"transform":0,"reserved":[0,26,0,0],"focused":true}]'
tall='[{"width":1920,"height":1080,"scale":1,"transform":3,"reserved":[0,26,0,0],"focused":true}]'
printf '[Desktop Entry]\nType=Application\nName=t\nExec=%s %%U\n' "$T/bin/test-chrome" >"$T/data/applications/test-chrome.desktop"
printf '[Default Applications]\ntext/html=test-chrome.desktop\napplication/pdf=org.pwmt.zathura-pdf-mupdf.desktop\n' >"$T/config/mimeapps.list"
cat >"$T/hypr.lua" <<LUA
hl.config({ misc = { disable_hyprland_logo = true, disable_splash_rendering = true }, animations = { enabled = false }, general = { border_size = 0 }, ecosystem = { no_update_news = true, no_donation_nag = true } })
LUA
# The checks run beside that Hyprland, not from its start event: on some GPUs a
# nested one never draws a frame, and where a window goes is settled before that.
cat >"$T/run.sh" <<RUN
env LD_PRELOAD="$T/shim.so" cage -- env -u LD_PRELOAD Hyprland --config "$T/hypr.lua" >"$T/hypr.log" 2>&1 &
for i in \$(seq 1 60); do
  sleep 0.5
  for d in $T/rt/hypr/*/; do [ -S "\$d/.socket.sock" ] && export HYPRLAND_INSTANCE_SIGNATURE=\$(basename "\$d"); done
  [ -n "\${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ "\$(hyprctl monitors -j 2>/dev/null | jq length)" = 1 ] && break
done
export WAYLAND_DISPLAY=\$(hyprctl instances -j | jq -r '.[0].wl_socket')
[ -S "$T/rt/\$WAYLAND_DISPLAY" ] || { echo "no private display"; exit 2; }
bad=0
settle() { for i in \$(seq 1 60); do [ "\$(hyprctl clients -j | jq length)" -ge "\$1" ] && break; sleep 0.25; done; sleep 0.7; }
say() { if [ "\$2" = "\$3" ]; then echo "ok    \$1"; else echo "WRONG \$1: wanted \$3, got \$2"; bad=1; fi; }
# Positions are from the screen's corner, wherever the undrawn one thinks it is.
origin() { hyprctl monitors -j | jq -c '.[0]|[.x,.y]'; }
O=\$(origin)
newest() { hyprctl clients -j | jq -c --arg c "\$1" --argjson o "\$O" '[.[]|select(.class|test(\$c))]|last|[.floating,.size,[.at[0]-\$o[0],.at[1]-\$o[1]]]'; }
echo '$wide' >$T/monitor
want='[true,[1040,877],[480,74]]'
foot sleep 100 & settle 1
$repo/bin/strap-open $T/one.pdf & settle 2
say "a PDF floats, in place" "\$(newest zathura)" "\$want"
say "the PDF has the keyboard" "\$(hyprctl activewindow -j | jq -r .class)" "org.pwmt.zathura"
say "the tile under it is still a tile" "\$(newest foot | jq -c '.[0]')" "false"
$repo/bin/strap-open $T/page.html & settle 3
say "a page floats in a window of its own" "\$(newest '^(chrome|chromium)-')" "\$want"
echo '$tall' >$T/monitor
$repo/bin/strap-open $T/one.pdf & settle 4
say "on an upright screen it is wider: 90%" "\$(hyprctl activewindow -j | jq -c '[.floating,.size]')" "[true,[972,1705]]"
test-chrome --new-window about:blank & settle 5
say "an ordinary browser window is still a tile" "\$(newest '^(google-chrome|chromium)\$' | jq -c '.[0]')" "false"
sleep 9
zathura $T/one.pdf & settle 6
say "a PDF opened some other way later is still a tile" "\$(hyprctl activewindow -j | jq -c '[.class,.floating]')" '["org.pwmt.zathura",false]'
[ -s $T/notes ] && { cat $T/notes; bad=1; }
echo "exit \$bad"
kill %1
RUN
# cage offers version 5 of the window protocol and Hyprland insists on 6, which
# the library under cage has: ask that library for 6.
cc -shared -fPIC -o "$T/shim.so" -ldl -xc - <<'C' || exit 2
#define _GNU_SOURCE
#include <dlfcn.h>
void *wlr_xdg_shell_create(void *display, unsigned version) {
  void *(*real)(void *, unsigned) = dlsym(RTLD_NEXT, "wlr_xdg_shell_create");
  return real(display, version < 6 ? 6 : version);
}
C
env -u DISPLAY -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE XDG_RUNTIME_DIR="$T/rt" XDG_CONFIG_HOME="$T/config" XDG_CACHE_HOME="$T/cache" \
  XDG_DATA_HOME="$T/data" XDG_DATA_DIRS=/usr/local/share:/usr/share PATH="$T/bin:$PATH" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
  timeout 90 dbus-run-session -- bash "$T/run.sh" >"$T/out" 2>"$T/err"
[[ -s $T/out ]] || { echo "reader.sh: the private Hyprland did not run"; tail -15 "$T/hypr.log"; exit 2; }
cat "$T/out"
grep -q '^exit 0$' "$T/out"
