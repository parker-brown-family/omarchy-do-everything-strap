import QtQuick
import Quickshell
import Quickshell.Io

// The always-on half: watches the store that only bin/strap writes, owns the
// one strap window, and answers `omarchy-shell strap summon|toggle|show|hide`.
// Nothing here writes the store; ticking a step runs bin/strap like an agent.
Scope {
  id: root

  property var shell: null
  property var manifest: null
  property string omarchyPath: ""
  // Where this plugin lives on disk, for bin/strap and bin/strap-ask.
  property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")

  readonly property string storePath: Quickshell.env("STRAP_FILE")
    || ((Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/strap/strap.json")

  property var items: []
  // What you are about, one level above the cards: [{id, name, about}].
  property var initiatives: []
  property bool loaded: false
  // Why the list on screen may not be current; shown above everything.
  property string loadError: ""
  // The last action that failed (a tick, a copy, an open); cleared by a click.
  property string actionError: ""
  property bool shown: false

  // How big the window draws everything (Ctrl+wheel, Ctrl+= / Ctrl+- / Ctrl+0).
  // Kept in its own small file beside the list, so it survives closing the
  // window and restarting the shell; the list file itself stays agents' only.
  property real zoom: 1.0
  readonly property real zoomMin: 0.7
  readonly property real zoomMax: 1.8
  readonly property string uiPath: storePath.replace(/[^\/]*$/, "") + "strap-ui.json"
  function setZoom(z) {
    z = Math.round(Math.max(zoomMin, Math.min(zoomMax, z)) * 10) / 10
    if (Math.abs(z - zoom) < 0.001) return
    zoom = z
    uiFile.setText(JSON.stringify({ zoom: z }) + "\n")
  }
  FileView {
    id: uiFile
    path: root.uiPath
    preload: false
    printErrors: false
    atomicWrites: true
  }
  Process {
    running: true
    command: ["sh", "-c", '[ -f "$1" ] && exec head -c 200 -- "$1"', "sh", root.uiPath]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var z = JSON.parse(text).zoom
          if (typeof z === "number" && z >= root.zoomMin && z <= root.zoomMax) root.zoom = z
        } catch (e) {}
      }
    }
  }

  // Ticked, or turned down: either way it asks nothing more of you.
  function shut(it) { return it.status === "done" || it.status === "dropped" }
  // Not started yet: its --from day is still to come, so it is not counted.
  property string today: isoToday()
  function isoToday() { return Qt.formatDate(new Date(), "yyyy-MM-dd") }
  function later(it) { return !shut(it) && !!it.from && it.from > today }
  readonly property int laterCount: items.filter(later).length
  readonly property int openCount: {
    var n = 0
    for (var i = 0; i < items.length; i++) if (!shut(items[i]) && !later(items[i])) n++
    return n
  }
  readonly property int waitingCount: {
    var n = 0
    for (var i = 0; i < items.length; i++) if (items[i].status === "waiting" && !later(items[i])) n++
    return n
  }

  // A bad file keeps the last good list on screen, marked as stale.
  // The same text again is not news: rebuilding the cards from it would throw
  // the strips back to their left ends every few seconds.
  property string lastText: ""
  function parse(text, stamp) {
    if (moves.length) return
    lastStamp = stamp
    if (loaded && loadError === "" && text === lastText) return
    lastText = text
    try {
      var d = JSON.parse(text)
      check(d)
      // The file is already in the order to show: bin/strap arranges it.
      items = d.items.map(withHandoff)
      initiatives = d.initiatives || []
      good = { items: items, initiatives: initiatives }
      loadError = ""
    } catch (e) {
      return stale("The list file is damaged, so this may be out of date (" + e + ").")
    }
    loaded = true
  }
  // The list as the file last had it. When the file can't be read, what is on
  // screen goes back to this, so a tick that was not written doesn't stay ticked.
  property var good: ({ items: [], initiatives: [] })
  function stale(why) {
    if (items !== good.items) items = good.items
    if (initiatives !== good.initiatives) initiatives = good.initiatives
    loadError = why
    loaded = true
  }

  // A handoff is read, dragged and found like any other file on the card, unless
  // the agent attached the same file under a name of its own.
  function withHandoff(x) {
    var out = Object.assign({}, x)
    if (x.steps) out.steps = x.steps.map(withHandoff)
    if (x.handoff && !x.artifacts.some(function(f) { return f.path === x.handoff }))
      out.artifacts = x.artifacts.concat([{ label: "Handoff", path: x.handoff, kind: "markdown" }])
    return out
  }

  // The most this draws, the same as bin/strap lets in. Agents write the file,
  // and this runs in the bar, so a list past any of these is never mapped or shown.
  readonly property int mostBytes: 1048576
  readonly property int mostCards: 500
  readonly property int mostInitiatives: 60
  readonly property int mostSteps: 60
  readonly property int mostFiles: 40
  // bin/strap stops at 4000 characters; an emoji is one there and two here.
  readonly property int mostLetters: 8000

  // What the window reads without asking, so one bad card can't blank the rest.
  function check(d) {
    function all(list, most, what, words, then) {
      if (!Array.isArray(list)) throw "a part of it is not a list"
      if (list.length > most) throw "it holds " + list.length + " " + what + " in one place, and " + most + " is the most"
      list.forEach(function(x) {
        if (!x || words.some(function(k) { return typeof x[k] !== "string" })) throw "a card or a file in it is incomplete"
        for (var k in x) if (typeof x[k] === "string" && x[k].length > root.mostLetters) throw "a card or a file in it has " + x[k].length + " characters in one field"
        if (then) then(x)
      })
    }
    function files(x) {
      if (x.handoff !== undefined && typeof x.handoff !== "string") throw "a card's handoff is not a file"
      all(x.artifacts, mostFiles, "files", ["label"], function(f) { if (typeof (f.path || f.url) !== "string") throw "a file on a card has no address" })
    }
    all(d && d.items, mostCards, "cards", ["id", "title", "status"], function(x) { files(x); all(x.steps, mostSteps, "steps", ["id", "title", "status"], files) })
    all(d.initiatives || [], mostInitiatives, "initiatives", ["id", "name"])
  }

  // The file is watched here and read below. FileView would load all of it,
  // whatever its size, so it never loads it.
  FileView {
    path: root.storePath
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: soon.start()
  }
  // However often the file is written, it is read at most four times a second.
  Timer { id: soon; interval: 250; onTriggered: root.refresh() }
  // bin/strap replaces the file by rename; if inotify does not rearm on the
  // new inode the watcher goes quiet, so look again every few seconds too.
  Timer { interval: 4000; repeat: true; running: true; triggeredOnStart: true; onTriggered: { root.today = root.isoToday(); root.refresh() } }

  // Which version of the file is on screen. The same one is not read again.
  property string lastStamp: ""
  property bool readAgain: false
  function refresh() {
    if (reader.running) { readAgain = true; return }
    readAgain = false
    reader.command = ["sh", "-c", reader.script, "sh", storePath, lastStamp, String(mostBytes)]
    reader.running = true
  }
  Process {
    id: reader
    // Prints the stamp, then the file. A size that is refused is never read,
    // and one that grows while it is read is cut off at the same limit.
    readonly property string script: 'd=${1%/*}; [ -d "$d" ] && [ ! -x "$d" ] && exit 4\n'
      + '[ -e "$1" ] || exit 3\n'
      + '[ -f "$1" ] && [ -r "$1" ] || exit 4\n'
      + 'size=$(stat -Lc %s -- "$1") && stamp=$(stat -Lc "%d %i %s %y %z" -- "$1") || exit 4\n'
      + '[ "$stamp" = "$2" ] && exit 5\n'
      + '[ "$size" -gt "$3" ] && exit 6\n'
      + 'printf "%s\\n" "$stamp"; exec head -c "$3" -- "$1"'
    stdout: StdioCollector { id: got }
    property bool late: false
    onExited: function(code) {
      var wasLate = late
      late = false
      if (root.readAgain) return Qt.callLater(root.refresh)
      // What you just did is still being written; the file is read again after it.
      if (wasLate || root.moves.length) return
      if (code === 0) {
        var cut = got.text.indexOf("\n")
        return root.parse(got.text.slice(cut + 1), got.text.slice(0, cut))
      }
      if (code === 5) return
      root.lastStamp = ""
      if (code === 3) {
        root.good = { items: [], initiatives: [] }
        root.lastText = ""
        root.stale("")
      } else if (code === 6) {
        root.stale("The list file is over " + root.mostBytes / 1048576 + " MB, too big to show, so this may be out of date. Shorten it or move it away.")
      } else {
        root.stale("Can't read the list file, so this may be out of date.")
      }
    }
  }
  // A read takes milliseconds. One that hangs, on a disk that stopped answering,
  // is ended and said; the next look tries again.
  Timer {
    interval: 5000
    running: reader.running
    onTriggered: {
      reader.late = true
      root.lastStamp = ""
      if (!root.moves.length) root.stale("The list file did not answer for 5 seconds, so this may be out of date.")
      reader.signal(9)
    }
  }

  // ---- actions: every one is a program, and every failure is shown ----
  Component {
    id: jobComponent
    Process {
      id: job
      property string okNote: ""
      property string failNote: ""
      stderr: StdioCollector { id: errOut }
      onExited: function(code) {
        if (code === 0) {
          if (okNote) root.notify(okNote)
        } else {
          var why = errOut.text ? errOut.text.trim().replace(/^strap[-a-z]*: /, "") : "exit " + code
          root.actionError = failNote + ": " + why
        }
        job.destroy()
      }
    }
  }
  function job(argv, okNote, failNote) {
    var p = jobComponent.createObject(root, { command: argv, okNote: okNote || "", failNote: failNote })
    p.running = true
  }
  function notify(text) { Quickshell.execDetached(["notify-send", "-a", "Do Everything Strap", text]) }
  // One encoder for every file link: each path segment percent-encoded, so
  // '#', '%', spaces and newlines stay part of the name.
  function fileUri(path) {
    return "file://" + path.split("/").map(function(seg) { return encodeURIComponent(seg) }).join("/")
  }

  // Everything the window changes is written one after another, in the order it
  // was asked for: an undo never overtakes the tick it undoes, and holding a
  // move key never lands the moves out of order. It shows at once, so the next key
  // acts on what is there now; until the last is written the screen is ahead of
  // the file, and parse() leaves it. Then the file is read again, so a change
  // that was refused goes back.
  function setStatus(id, status) { queueMove(id, ["status", id, status, "--by", "person"]); items = marked(items, id, status) }
  function marked(list, id, status) {
    return list.map(function(x) {
      return x.id === id ? Object.assign({}, x, { status: status })
        : id.indexOf(x.id + ".") === 0 ? Object.assign({}, x, { steps: marked(x.steps, id, status) }) : x
    })
  }
  property var moves: []
  function move(id, place) { queueMove(id, ["move", id, String(place)]); items = moved(items, id, place - 1) }
  function moveInitiative(id, place) {
    queueMove(id, ["initiative", id, "--place", String(place)])
    for (var i = 0, out = initiatives.slice(); i < out.length; i++)
      if (out[i].id === id) { out.splice(place - 1, 0, out.splice(i, 1)[0]); break }
    initiatives = out
  }
  function unpin(id) { queueMove(id, ["unpin", id]) }
  function queueMove(id, argv) {
    var last = moves.length - 1
    // The first is already running; a later move of the same card replaces it.
    if (last > 0 && moves[last][1] === id && moves[last][0] !== "status" && argv[0] !== "status") moves = moves.slice(0, -1)
    moves = moves.concat([argv])
    if (moves.length === 1) mover.start()
  }
  function moved(list, id, to) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].id !== id && id.indexOf(list[i].id + ".") !== 0) continue
      var out = list.slice()
      if (list[i].id === id) {
        out.splice(to, 0, out.splice(i, 1)[0])
        return out
      }
      out[i] = Object.assign({}, list[i], { steps: moved(list[i].steps, id, to) })
      return out
    }
    return list
  }
  Process {
    id: mover
    // The rest wait for this one, so it may not take forever.
    function start() { command = ["timeout", "-k", "1", "15", root.pluginDir + "/bin/strap"].concat(root.moves[0]); running = true }
    stderr: StdioCollector { id: moveErr }
    onExited: function(code) {
      var was = root.moves[0]
      if (code !== 0) root.actionError = (was[0] === "status" ? "Couldn't mark " + was[1] + " " + was[2] : "Couldn't move it") + ": " + (code === 124 || code === 137 ? "it took longer than 15 seconds" : moveErr.text.trim().replace(/^strap: /, ""))
      root.moves = root.moves.slice(1)
      if (root.moves.length) return Qt.callLater(start)
      root.lastText = ""
      root.lastStamp = ""
      root.refresh()
    }
  }
  function open(art) { job([pluginDir + "/bin/strap-open", art.path || art.url], "", "Couldn't open " + art.label) }
  function copyPath(art) { job(["wl-copy", art.path || art.url], "Path copied: " + (art.path || art.url), "Couldn't copy the path") }
  function copyFile(art) {
    if (!art.path) return copyPath(art)
    job(["wl-copy", "--type", "text/uri-list", fileUri(art.path) + "\r\n"], "File copied: " + art.label, "Couldn't copy the file")
  }
  function drag(art) {
    if (!art.path) return copyPath(art)
    job([pluginDir + "/bin/strap-drag", art.path], "", "Couldn't open the drag window for " + art.label)
  }
  // Terminal Delight opens what you dropped without asking again, if this shell
  // says you dropped it: each press makes a code, good once and for ten seconds,
  // and "pressed" below is where it asks. Only the window's own pointer and keys
  // lead here, so nothing can have a press made up by asking the shell for one.
  property var presses: ({})
  function press() {
    var code = Qt.md5(Math.random() + " " + Math.random() + " " + Date.now())
    presses[code] = Date.now()
    return ["--press", code]
  }
  function wasPressed(code) {
    var at = presses[code]
    delete presses[code]
    return at !== undefined && Date.now() - at < 10000
  }
  function ask(itemId, initiative) {
    job([pluginDir + "/bin/strap-ask"].concat(press(), itemId ? ["--item", itemId] : initiative ? ["--initiative", initiative] : []), "", "Couldn't open an agent")
  }

  // An agent in the item's own folder, told the item and its handoff, that starts at once.
  function pickup(itemId) { job([pluginDir + "/bin/strap-ask"].concat(press(), ["--pickup", itemId]), "", "Couldn't open an agent") }

  function toggle() { shown = !shown }
  // For a key: one press always ends with the strap here and listening, or
  // gone. Open but without the keyboard (behind something, or on another
  // workspace), it is put up again where you are instead of being hidden.
  function summon() {
    if (shown && window && !window.focused) {
      shown = false
      Qt.callLater(function() { root.shown = true })
    } else toggle()
  }

  Component { id: windowComponent; StrapWindow {} }
  property var window: null
  onShownChanged: {
    if (shown && !window) window = windowComponent.createObject(root, { service: root })
    if (window) window.visible = shown
    // A card due tomorrow may not have been when the list was last written.
    if (shown) job([pluginDir + "/bin/strap", "arrange"], "", "Couldn't put the cards in order")
  }

  // A launcher entry, so Super+Space finds "Do Everything Strap". Written
  // when the plugin loads, only over a file this plugin wrote (the marker
  // line), and with the icon's absolute path filled in.
  readonly property string desktopDest: Quickshell.env("HOME") + "/.local/share/applications/brownfamilysports.strap.desktop"
  Component.onCompleted: {
    Quickshell.execDetached(["sh", "-c",
      'dest=$2; [ -e "$dest" ] && ! grep -q "^X-Strap-Plugin-Managed=true$" "$dest" && exit 0\n'
      + 'mkdir -p "${dest%/*}" && tmp=$(mktemp "${dest%/*}/.strap.XXXXXX") || exit 0\n'
      + 'sed "s|@ICON@|$3|" "$1" >"$tmp" && chmod 644 "$tmp" && mv -f "$tmp" "$dest" || rm -f "$tmp"\n',
      "sh", pluginDir + "/strap.desktop", desktopDest, pluginDir + "/icon.svg"])
  }

  IpcHandler {
    target: "strap"
    function toggle(): void { root.toggle() }
    function summon(): void { root.summon() }
    function show(): void { root.shown = true }
    function hide(): void { root.shown = false }
    function pressed(code: string): string { return root.wasPressed(code) ? "yes" : "no" }
  }
}
