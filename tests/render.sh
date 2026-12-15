#!/bin/bash
# Renders the strap window on a private X display (Xvfb) from a given store and
# saves a picture. Nothing reaches the desktop it runs from. Omarchy's real
# Commons theme is used; the shell around the plugin is a stand-in.
#
# Usage: tests/render.sh STORE.json OUT.png [WIDTHxHEIGHT] [CARD_INDEX]
#   CLICKS="x,y[,button[,ctrl]] ..."  clicks before the picture (button 4/5 = wheel; a 4th field ctrl holds Ctrl);  MIDCMD="..." then runs (the
#   store can be changed under the open window);  CLICKS2 clicks after it.
#   KEYS="Down space F1 ..."  keys pressed after CLICKS (xdotool names).
#   Every program the window can start is a stand-in that logs to actions.log.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$here/.." && pwd)
store=$(realpath "$1") out=$(realpath -m "$2") size=${3:-1040x660} card=${4:-0}
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
for t in xvfb-run quickshell import; do command -v $t >/dev/null || { echo "render.sh: needs $t" >&2; exit 2; }; done
T=$(mktemp -d); trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/shell/plugin" "$T/rt" "$T/fakebin"; chmod 700 "$T/rt"
ln -s "$omarchy/shell/Commons" "$T/shell/Commons"
ln -s "$omarchy/shell/Ui" "$T/shell/Ui"
cp "$repo"/{Service,StrapWindow,StrapKeys,KeyHelp,StrapFind}.qml "$T/shell/plugin/"
cp -r "$repo/bin" "$T/shell/plugin/"
# Clicks in a test must not open anything: stand-ins log instead.
for b in xdg-open wl-copy notify-send gio uwsm-app ripdrag; do printf '#!/bin/sh\necho "%s $*" >>"%s/actions.log"\n' "$b" "$T" >"$T/fakebin/$b"; chmod +x "$T/fakebin/$b"; done
W=${size%x*} H=${size#*x}
cat >"$T/shell/shell.qml" <<QML
import Quickshell
import QtQuick
import "plugin" as Plugin
ShellRoot {
  Plugin.Service {
    id: svc
    Component.onCompleted: shown = true
    onWindowChanged: if (window) { window.implicitWidth = $W; window.implicitHeight = $H; window.select($card) }
  }
}
QML
export HOME_REAL=$HOME XDG_RUNTIME_DIR=$T/rt STRAP_FILE=$store PATH=$T/fakebin:$PATH
unset WAYLAND_DISPLAY
# A private display has no graphics card, whatever driver the session asks for.
export __GLX_VENDOR_LIBRARY_NAME=mesa
xvfb-run -a -s "-screen 0 ${W}x${H}x24" bash -c "
  QT_QPA_PLATFORM=xcb quickshell -p '$T/shell' >'$T/qs.log' 2>&1 &
  qs=\$!
  for i in \$(seq 1 40); do grep -q 'Configuration Loaded' '$T/qs.log' 2>/dev/null && break; sleep 0.25; done
  sleep 2
  for c in \${CLICKS:-}; do IFS=, read -r cx cy cb cm <<<\"\$c\"; xdotool mousemove \$cx \$cy; [ -n \"\$cm\" ] && xdotool keydown \$cm; xdotool click \${cb:-1}; [ -n \"\$cm\" ] && xdotool keyup \$cm; sleep 0.5; done
  if [ -n \"\${KEYS:-}\" ]; then xdotool search --name 'Do Everything Strap' windowfocus; sleep 0.3; for k in \$KEYS; do xdotool key \$k; sleep 0.25; done; sleep 0.6; fi
  if [ -n \"\${MIDCMD:-}\" ]; then bash -c \"\$MIDCMD\"; sleep 5; fi
  for c in \${CLICKS2:-}; do xdotool mousemove \${c%,*} \${c#*,} click 1; sleep 0.8; done
  import -window root '$out'
  kill \$qs
"
grep -iE 'error|warn|TypeError|ReferenceError' "$T/qs.log" | grep -v propagateComposedEvents | head -20
[[ -s $T/actions.log ]] && sed 's/^/action: /' "$T/actions.log"
[[ -s $out ]] && echo "saved $out"
