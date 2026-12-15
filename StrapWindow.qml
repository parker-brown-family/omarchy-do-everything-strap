import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import qs.Commons as Commons

// The strap: a belt of cards across the top, the open card below it, and
// under the open card its steps and its files. An ordinary window titled
// "Do Everything Strap", so a window rule can float it.
//
// Everything shown here was written by an agent, so every Text that shows
// store data is PlainText: a "why" holding HTML stays characters on screen
// and never loads an image.
FloatingWindow {
  id: win

  property var service: null
  // While the agent button is carried, the list as it was when it was picked up:
  // an agent that changes a card then must not move the row under the pointer.
  property var held: null
  readonly property var allItems: held ? held.items : service ? service.items : []
  // Picking an initiative keeps only its cards on the belt; "" is all of them.
  property string iniId: ""
  readonly property var initiatives: [{ id: "", name: "All", about: "" }].concat(held ? held.initiatives : service ? service.initiatives : [])
  readonly property int iniAt: {
    for (var i = 0; i < initiatives.length; i++) if (initiatives[i].id === iniId) return i
    return 0
  }
  readonly property var ini: initiatives[iniAt]
  readonly property var items: ini.id === "" ? allItems : allItems.filter(function(it) { return it.initiative === ini.id })
  function iniName(it) {
    for (var i = 1; it && i < initiatives.length; i++) if (initiatives[i].id === it.initiative) return initiatives[i].name
    return ""
  }
  function pickInitiative(i, stay) {
    if (i < 0 || i >= initiatives.length) return
    if (initiatives[i].id !== iniId) { iniId = initiatives[i].id; selId = ""; stepId = ""; fileIndex = 0 }
    zone = stay ? "inis" : "belt"
    reveal()
  }
  // The same step from wherever the light is: its place in the row is kept.
  function moveInitiative(d) { pickInitiative(iniAt + d, at === "inis") }

  // The open card and step are held by id, never by position: a reload can
  // reorder the belt, and the next click must still act on the same item.
  property string selId: ""
  property string stepId: ""
  readonly property int current: {
    for (var i = 0; i < items.length; i++) if (items[i].id === selId) return i
    return items.length ? 0 : -1
  }
  readonly property var item: current >= 0 ? items[current] : null
  readonly property bool selectionLost: selId !== "" && item !== null && item.id !== selId
  // The step on show: the one picked, else the first still open, else the first.
  readonly property var step: {
    if (!item || !item.steps.length) return null
    var i
    for (i = 0; i < item.steps.length; i++) if (item.steps[i].id === stepId) return item.steps[i]
    for (i = 0; i < item.steps.length; i++) if (!shut(item.steps[i])) return item.steps[i]
    return item.steps[0]
  }
  readonly property int stepIndex: step ? item.steps.indexOf(step) : -1
  // The files on show: the item's own, then those of the step on show.
  readonly property var files: {
    var out = [], i
    if (!item) return out
    for (i = 0; i < item.artifacts.length; i++) out.push({ art: item.artifacts[i], from: "" })
    if (step) for (i = 0; i < step.artifacts.length; i++) out.push({ art: step.artifacts[i], from: step.title })
    return out
  }

  // ---- the lit thing: exactly one of the open card, a step or a file ----
  // Three sections, top to bottom: the belt, the steps, the files. Left and
  // right move along the row the light is in; up and down change section, and
  // in the files, which are a column, walk the rows first. `at` is where the light is, after checking that
  // the steps or files it was on are still there.
  property string zone: "belt"
  property int fileIndex: 0
  readonly property string at: zone === "steps" && step ? "steps" : zone === "files" && files.length ? "files"
    : zone === "inis" && initiatives.length > 1 ? "inis" : "belt"
  readonly property int fileAt: Math.max(0, Math.min(fileIndex, files.length - 1))
  readonly property bool focused: keyRoot.Window.active
  property bool helpOpen: false
  // What has been typed on the F1 page, and which result Enter would run.
  property string helpQuery: ""
  property int helpPick: 0
  onHelpOpenChanged: { helpQuery = ""; helpPick = 0 }
  readonly property var helpFound: helpQuery ? strapKeys.matches(helpQuery) : []

  // "/": the search over everything (StrapFind.qml).
  property bool findOpen: false
  readonly property var finder: findPage
  // From a search result to the thing itself, lit where it lives.
  function goTo(h) {
    findOpen = false
    if (h.kind === "initiative") return pickInitiative(h.iniIndex, false)
    // Its card may belong to an initiative that is not the one picked.
    if (ini.id !== "" && h.item.initiative !== ini.id) iniId = ""
    selId = h.item.id
    stepId = h.step ? h.step.id : ""
    fileIndex = 0
    zone = h.kind === "step" ? "steps" : "belt"
    if (h.kind === "file") for (var i = 0; i < files.length; i++) if (files[i].art === h.art) lightFile(i)
    reveal()
  }

  function select(i) {
    if (i < 0 || i >= items.length) return
    selId = items[i].id
    stepId = ""
    fileIndex = 0
    zone = "belt"
    reveal()
  }
  function lightStep(i) {
    if (!item || i < 0 || i >= item.steps.length) return
    stepId = item.steps[i].id
    zone = "steps"
    reveal()
  }
  function lightFile(i) {
    if (step) stepId = step.id
    fileIndex = i
    zone = "files"
    reveal()
  }
  function moveCard(d) { select(current + d) }
  function moveAlong(d) {
    if (at === "inis") return moveInitiative(d)
    if (at === "belt" || !step) return moveCard(d)
    var i = stepIndex + d
    if (i < 0 || i >= item.steps.length) return
    if (at === "steps") return lightStep(i)
    // In the files: the next step's files, with the light still among them.
    stepId = item.steps[i].id
    if (files.length) lightFile(Math.min(fileIndex, files.length - 1)); else lightStep(i)
  }
  function moveDown() {
    if (at === "inis") { zone = "belt"; reveal() }
    else if (at === "belt" && step) lightStep(stepIndex)
    else if (at !== "files" && files.length) lightFile(0)
    else if (at === "files" && fileAt + 1 < files.length) lightFile(fileAt + 1)
    else scrollPane(0.3)
  }
  function moveUp() {
    if (at === "files" && fileAt > 0) lightFile(fileAt - 1)
    else if (at === "files" && step) lightStep(stepIndex)
    else if (at === "steps" || at === "files") { zone = "belt"; reveal() }
    else if (at === "belt" && initiatives.length > 1) { zone = "inis"; reveal() }
    else scrollPane(-0.3)
  }
  function jump(d) {
    var stops = ["belt"]
    if (step) stops.push("steps")
    if (files.length) stops.push("files")
    if (initiatives.length > 1) stops.push("inis")
    var to = stops[(stops.indexOf(at) + d + stops.length) % stops.length]
    if (to === "steps") lightStep(stepIndex)
    else if (to === "files") lightFile(0)
    else { zone = to; reveal() }
  }
  function askNew() { if (service) service.ask("", ini.id ? ini.name : "") }
  // "Go" for an agent: the open card, or the step the light is on.
  function pickup(x) {
    service.pickup(x.id)
    say("Opening an agent to pick up: " + x.title)
  }
  function pickupLit() {
    if (at === "inis" && ini.id) return pickupInitiative(ini)
    if (at === "inis") return say("A picks up one initiative, card or step; → goes to the first initiative")
    if (!item) return
    var x = at === "steps" ? step : item
    if (shut(x)) return say("Already closed. Space reopens it")
    pickup(x)
  }
  function pickupInitiative(x) {
    if (!openIn(x).length) return say("Nothing open in " + x.name + " to pick up")
    service.pickup(x.id)
    say("Opening an agent to pick up: " + x.name)
  }
  function openIn(x) { return allItems.filter(function(it) { return it.initiative === x.id && !shut(it) }) }

  // ---- the agent button, dragged: what it is dropped on is what gets picked up ----
  // The list holds still meanwhile (held), so what is lit is what a drop picks up.
  property bool dragging: false
  property point dragAt
  // What a drop here would pick up: { id, level, x }, or why it would not: { no }.
  property var drop: null
  readonly property string dropId: dragging && drop && drop.id ? drop.id : ""
  function dragTo(x, y) {
    dragAt = Qt.point(x, y)
    if (!dragging) { held = { items: service.items, initiatives: service.initiatives }; dragging = true; said = "" }
    look()
  }
  function look() {
    var was = drop && drop.over, now = under(dragAt.x, dragAt.y)
    drop = now
    if ((now && now.over) !== was) dwell.restart()
  }
  function dragEnd() {
    look()
    var d = drop
    dragStop()
    // It may have been closed while it was being carried to.
    if (d && d.x && d.level !== "initiative") {
      var id = d.x.id, card = allItems.filter(function(it) { return it.id === id.split(".")[0] })[0]
      var now = card && id.indexOf(".") > 0 ? card.steps.filter(function(st) { return st.id === id })[0] : card
      if (!now || shut(now)) return say("Closed while you carried it there: " + d.x.title)
    }
    if (!d) return say("Nothing picked up. Drop it on an initiative, a card or a step")
    if (d.no) return say(d.no)
    if (d.level === "initiative") pickupInitiative(d.x); else pickup(d.x)
  }
  function dragStop() { dragging = false; held = null; drop = null; dwell.stop() }
  // Where on the stage the thing with this id is drawn, for what hangs off it.
  function boxOf(id) {
    var step = id.indexOf(".") > 0, top = id === "all" || id[0] === "i"
    var view = step ? stepStrip : top ? iniStrip : belt, list = step ? (item ? item.steps : []) : top ? initiatives : items
    for (var i = 0; i < list.length; i++) if (list[i].id === (id === "all" ? "" : id)) break
    var it = i < list.length ? view.itemAtIndex(i) : null
    if (it) {
      var r = it.box.mapToItem(stage, 0, 0, it.box.width, it.box.height), v = view.mapToItem(stage, 0, 0, view.width, view.height)
      var left = Math.max(r.x, v.x), right = Math.min(r.x + r.width, v.x + v.width), p = paneScroll.mapToItem(stage, 0, 0)
      if (right - left > 24 && (!step || r.y + r.height > p.y && r.y < p.y + paneScroll.height)) return { x: left, y: r.y, w: right - left, h: r.height }
    }
    // Run off the end of its row: the open card's own title stands for it.
    var t = pane.mapToItem(stage, 0, 0)
    return { x: t.x + 12, y: t.y + 10, w: 320, h: 40 }
  }
  function holds(box, x, y) {
    if (!box || !box.visible) return false
    var p = stage.mapToItem(box, x, y)
    return p.x >= 0 && p.y >= 0 && p.x < box.width && p.y < box.height
  }
  function boxAt(view, x, y) {
    var p = stage.mapToItem(view.contentItem, x, y), it = view.itemAt(p.x, p.y)
    return it && holds(view, x, y) && holds(it.box, x, y) ? it : null
  }
  function aim(level, x) { return shut(x) ? { over: x.id, no: "Already closed: " + x.title } : { over: x.id, id: x.id, level: level, x: x } }
  function under(x, y) {
    var it = initiatives.length > 1 ? boxAt(iniStrip, x, y) : null
    if (it) return !it.modelData.id ? { over: "all", no: "All is every initiative. Drop it on one" }
      : !openIn(it.modelData).length ? { over: it.modelData.id, no: "Nothing open in " + it.modelData.name }
      : { over: it.modelData.id, id: it.modelData.id, level: "initiative", x: it.modelData }
    if ((it = boxAt(belt, x, y))) return aim("card", it.modelData)
    if (!item || !holds(pane, x, y)) return null
    // The open card's own pane is the card, except where a step shows.
    if (holds(paneScroll, x, y)) {
      if (step && (it = boxAt(stepStrip, x, y))) return aim("step", it.modelData)
      if (step && holds(stepDetail, x, y)) return aim("step", step)
      for (var i = 0; i < fileRows.count; i++)
        if (files[i] && files[i].from && holds(fileRows.itemAt(i), x, y)) return aim("step", step)
    }
    return aim("card", item)
  }
  // Held still over an initiative it opens its cards; over a card, its steps. So
  // one drag reaches a step of any card.
  Timer {
    id: dwell
    interval: 650
    onTriggered: {
      var d = win.drop, i
      if (!win.dragging || !d || !d.over) return
      if (d.over === "all" || d.over[0] === "i") {
        for (i = 0; i < win.initiatives.length; i++) if (win.initiatives[i].id === (d.over === "all" ? "" : d.over) && i !== win.iniAt) return win.pickInitiative(i, false)
      } else for (i = 0; i < win.items.length; i++) if (win.items[i].id === d.over && i !== win.current) return win.select(i)
    }
  }
  // Near either end of a row, the row runs on; near the foot or the head of the pane, so does it.
  // By the clock and not by the frame, so a slow screen runs on as fast.
  FrameAnimation {
    running: win.dragging
    onTriggered: {
      var ticks = Math.min(0.25, frameTime) / 0.016
      var x = win.dragAt.x, y = win.dragAt.y, strips = [iniStrip, belt, stepStrip], edge = 44, before
      for (var i = 0; i < strips.length; i++) {
        var v = strips[i]
        if (!v.visible || !v.parent.visible || !win.holds(v, x, y) || (v === stepStrip && !win.holds(paneScroll, x, y))) continue
        before = v.contentX
        var px = stage.mapToItem(v, x, y).x, by = px < edge ? px - edge : px > v.width - edge ? px - v.width + edge : 0
        if (by) win.runTo(v, v.contentX + by / 2.4 * ticks)
        if (v.contentX !== before) return win.look()
      }
      if (!win.holds(paneScroll, x, y)) return
      var py = stage.mapToItem(paneScroll, x, y).y, dy = py < edge ? py - edge : py > paneScroll.height - edge ? py - paneScroll.height + edge : 0
      before = paneScroll.contentY
      if (dy) win.scrollTo(before + dy / 5 * ticks)
      if (paneScroll.contentY !== before) win.look()
    }
  }
  // Said before you let go: where the agent will open and what it will read.
  // For an initiative, as initiative_folder in bin/strap has it.
  function folderOf(x) {
    var n = {}, best = ""
    openIn(x).forEach(function(it) { if (it.project) n[it.project] = (n[it.project] || 0) + 1 })
    openIn(x).forEach(function(it) { if (it.project && (!best || n[it.project] > n[best])) best = it.project })
    return best
  }
  function cardOf(x) {
    var id = x.id.split(".")[0]
    for (var i = 0; i < allItems.length; i++) if (allItems[i].id === id) return allItems[i]
    return x
  }
  readonly property var tag: {
    if (!drop) return { head: "PICK UP", title: "Drop it on an initiative, a card or a step", lines: [] }
    if (drop.no) return { head: "", title: drop.no, lines: [] }
    var x = drop.x, top = drop.level === "initiative", folder, reads
    if (top) {
      var cards = openIn(x), n = cards.filter(function(it) { return it.handoff }).length
      folder = folderOf(x)
      reads = cards.length === 1 ? (n ? "its one card's handoff" : "its one card, no handoff yet") : cards.length + " cards" + (n === cards.length ? " and their handoffs" : ", " + n + (n === 1 ? " handoff" : " handoffs"))
    } else {
      folder = x.project || cardOf(x).project
      var h = x.handoff || cardOf(x).handoff
      reads = h ? h.replace(/^.*\//, "") : "no handoff yet, only the card"
    }
    return { head: "PICK UP THIS " + drop.level.toUpperCase(), title: top ? x.name : x.title,
      lines: [["opens in", folder ? folder.replace(/^\/home\/[^/]+/, "~") : "the strap's own folder"], ["reads", reads]] }
  }

  function nextYourMove() {
    for (var k = 1; k <= items.length; k++) {
      var i = (current + k) % items.length
      if (items[i].status === "waiting" && !later(items[i])) { if (i !== current) select(i); else say("This is the only card that is your move"); return }
    }
    say("Nothing is your move")
  }

  // The file a key acts on: the lit one, else the main file of the lit step
  // or card, else whatever file the other of the two has.
  function mainFile(x) {
    if (!x) return null
    for (var i = 0; i < x.artifacts.length; i++) if (x.artifacts[i].primary) return x.artifacts[i]
    return x.artifacts.length ? x.artifacts[0] : null
  }
  readonly property var fileHere: at === "files" && files[fileAt] ? files[fileAt].art
    : at === "steps" ? (mainFile(step) || mainFile(item)) : (mainFile(item) || mainFile(step))
  function withFile(what) {
    if (fileHere) service[what](fileHere)
    else say("No file on this one")
  }

  // ---- ticking, and taking it back ----
  // Every tick from this window, by key or by click, remembers the status it
  // replaced, so undo gives "your move" back as "your move".
  property var undoList: []
  function mark(x, status) {
    undoList = undoList.concat([{ id: x.id, was: x.status, title: x.title, selId: item.id, stepId: stepId, zone: at }])
    service.setStatus(x.id, status)
    say((status === "done" ? "Ticked: " : status === "dropped" ? "Not doing: " : "Reopened: ") + x.title + "   ·   U to undo")
  }
  function undo() {
    if (!undoList.length) return say("Nothing to undo")
    var u = undoList[undoList.length - 1]
    undoList = undoList.slice(0, -1)
    if (u.place) { if (u.pinned) service.move(u.id, u.place); else service.unpin(u.id) }
    else service.setStatus(u.id, u.was)
    selId = u.selId; stepId = u.stepId; zone = u.zone
    reveal()
    say("Undone: " + u.title)
  }
  // The next one not done after i, wrapping round to the ones before it.
  function nextOpen(list, i) {
    for (var k = 1; k < list.length; k++) {
      var j = (i + k) % list.length
      if (!shut(list[j])) return j
    }
    return -1
  }
  function tickLit() {
    var next
    if (!item) return
    if (at === "inis") return say("Space ticks a card or a step; ↓ goes to the cards")
    if (at === "files") return say("Space ticks a step or a card; Enter reads this file")
    if (at === "steps") {
      if (shut(step)) return mark(step, "open")
      next = nextOpen(item.steps, stepIndex)
      mark(step, "done")
      if (next >= 0) lightStep(next)
      else { zone = "belt"; reveal(); say("That was the last step. Space again closes the card   ·   U to undo") }
      return
    }
    if (shut(item)) return mark(item, "open")
    var n = openSteps(item)
    if (n > 0) {
      // A card with open steps is not closed from above; go to the next one.
      lightStep(!shut(item.steps[stepIndex]) ? stepIndex : nextOpen(item.steps, stepIndex))
      return say(n + (n === 1 ? " step" : " steps") + " still open. Space ticks this one")
    }
    next = nextOpen(items, current)
    mark(item, "done")
    if (next >= 0) select(next)
  }

  // A short line at the foot saying what a key just did, or why it did not.
  // "No" is an answer too, and the agent that asked hears it like a tick.
  function refuseLit() {
    if (!item) return
    if (at === "inis" || at === "files") return say("Delete turns down a card or a step; go to one first")
    var x = at === "steps" ? step : item, list = at === "steps" ? item.steps : items
    if (shut(x)) return say("Already closed. Space reopens it")
    var next = nextOpen(list, at === "steps" ? stepIndex : current), steps = at === "steps"
    mark(x, "dropped")
    if (next >= 0) { if (steps) lightStep(next); else select(next) }
  }
  function shut(it) { return it.status === "done" || it.status === "dropped" }

  // Moving a card by hand: it stays where you put it, whatever the rest do.
  function moveLit(d) {
    if (at === "inis") return placeInitiative(d)
    if (at === "files") return say("Cards and steps can be moved; files keep their order")
    if (at === "steps") place(step, item.steps, stepIndex + d)
    else if (item) place(item, items, current + d)
  }
  function placeInitiative(d) {
    var to = iniAt + d
    if (iniAt < 1 || to < 1 || to >= initiatives.length) return
    service.moveInitiative(ini.id, to)
    reveal()
    say("Moved: " + ini.name)
  }
  function place(x, list, to) {
    var from = list.indexOf(x), top = list === items ? items.filter(function(i) { return !shut(i) }).length : list.length
    if (list === items && shut(x)) return say("A closed card stays at the end")
    to = Math.max(0, Math.min(to, top - 1))
    if (to === from) return
    // With an initiative picked the neighbours are further apart than they
    // look: the place that counts is the one among all the cards.
    if (list === items) { to = allItems.indexOf(items[to]); from = allItems.indexOf(x) }
    undoList = undoList.concat([{ id: x.id, place: from + 1, pinned: x.place !== undefined || x.id.indexOf(".") > 0, title: x.title, selId: item.id, stepId: stepId, zone: at }])
    // Hold the light by name first: until something is picked it is only "the
    // first card" and "the first open step", which a move would change.
    selId = item.id
    if (step) stepId = step.id
    service.move(x.id, to + 1)
    reveal()
    say("Moved: " + x.title + "   ·   U to undo")
  }

  // ---- when: days are counted from the calendar, and an absent or unreadable
  // date is said as "no date", never as today ----
  property date now: new Date()
  Timer { interval: 60000; repeat: true; running: win.visible; triggeredOnStart: true; onTriggered: win.now = new Date() }
  readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  function dayOf(text) {
    var m = /^(\d{4})-(\d\d)-(\d\d)/.exec(text || "")
    return m ? new Date(+m[1], +m[2] - 1, +m[3]) : null
  }
  function daysTo(text) {
    var d = dayOf(text)
    return d ? Math.round((d - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000) : null
  }
  function dayWord(text) { var d = dayOf(text); return dayNames[d.getDay()] + " " + d.getDate() + " " + monthNames[d.getMonth()] }
  function dueWord(it) {
    var n = daysTo(it.due)
    return n === null ? "" : n < 0 ? -n + (n === -1 ? " day late" : " days late") : n === 0 ? "today" : n === 1 ? "tomorrow" : dayWord(it.due)
  }
  // A card with a --from day waits at the end until it comes, then asks to be started.
  function later(it) { return !!service && service.later(it) }
  function startWord(it) {
    var n = it.from && !shut(it) ? daysTo(it.from) : null
    return n === null ? "" : n > 0 ? "from " + dayWord(it.from) : "start now"
  }
  function dueSoon(it) { var n = daysTo(it.due); return n !== null && n <= 1 && !shut(it) }
  function ageWord(it) { var n = daysTo(it.created); return n === null ? "" : n >= 0 ? "new today" : -n + (n === -1 ? " day here" : " days here") }
  function whenLine(it) {
    if (!it) return ""
    var out = [], w = dueWord(it), at = /T(\d\d:\d\d)/.exec(it.due || "")
    out.push(!w ? "No date given" : (w.indexOf("late") > 0 ? w + ", was " + dayWord(it.due) : daysTo(it.due) <= 1 ? w + ", " + dayWord(it.due) : w) + (at ? " at " + at[1] : ""))
    if (startWord(it)) out.unshift(later(it) ? "Waits until " + dayWord(it.from) : "Start now, since " + dayWord(it.from))
    if (it.expects) out.push(it.expects + " is waiting on it")
    if (ageWord(it)) out.push(ageWord(it))
    return out.join("   ·   ")
  }
  readonly property int soonCount: allItems.filter(dueSoon).length

  property string said: ""
  function say(t) { said = t; saidTimer.restart() }
  Timer { id: saidTimer; interval: 5000; onTriggered: win.said = "" }

  // ---- keeping the lit thing in view ----
  function scrollTo(y) { paneScroll.contentY = Math.max(0, Math.min(y, Math.max(0, paneScroll.contentHeight - paneScroll.height))) }
  function scrollPane(part) { scrollTo(paneScroll.contentY + part * paneScroll.height) }
  function scrollHelp(part) { keyHelp.scroll(part) }
  function reveal() { Qt.callLater(revealNow) }
  function revealNow() {
    showInStrips()
    if (at === "belt" || at === "inis") return scrollTo(0)
    var box = at === "steps" ? stepsTray : fileRows.itemAt(fileAt)
    if (!box) return
    var top = box.mapToItem(card, 0, 0).y - glowRoom, bottom = top + box.height + 2 * glowRoom
    if (top < paneScroll.contentY || box.height + 2 * glowRoom > paneScroll.height) scrollTo(top)
    else if (bottom > paneScroll.contentY + paneScroll.height) scrollTo(bottom - paneScroll.height)
  }
  function showInStrips() {
    showIn(iniStrip, iniAt)
    showIn(belt, current)
    showIn(stepStrip, stepIndex)
  }
  // Whole, with room for its glow on both sides.
  function showIn(view, i) {
    if (i < 0) return
    view.forceLayout()  // a row just swapped still has the old one's places
    view.positionViewAtIndex(i, ListView.Contain)
    var it = view.itemAtIndex(i), room = view.leftMargin
    if (it) view.contentX = Math.max(it.x + it.width + room - view.width, Math.min(view.contentX, it.x - room))
  }
  // A changed list rebuilds both strips from their left ends.
  onItemsChanged: Qt.callLater(showInStrips)

  readonly property color ink: Commons.Color.foreground
  readonly property color dim: Commons.Color.muted
  readonly property color hot: Commons.Color.accent
  readonly property color bad: Commons.Color.urgent
  readonly property color bg: Commons.Color.background
  readonly property string family: Commons.Style.fontFamily
  function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
  function openSteps(it) {
    var n = 0, s = it && it.steps ? it.steps : []
    for (var i = 0; i < s.length; i++) if (!shut(s[i])) n++
    return n
  }
  // A vertical wheel over a sideways strip moves the strip, not the page.
  function wheelX(view, w) {
    runTo(view, view.contentX - (w.angleDelta.y !== 0 ? w.angleDelta.y : w.angleDelta.x))
    w.accepted = true
  }
  function runTo(view, x) {
    var min = view.originX - view.leftMargin
    var max = Math.max(min, view.originX + view.contentWidth + view.rightMargin - view.width)
    view.contentX = Math.max(min, Math.min(x, max))
  }
  function statusWord(s) { return s === "waiting" ? "your move" : s === "doing" ? "in hand" : s === "done" ? "done" : s === "dropped" ? "not doing" : "open" }

  // ---- size: Ctrl+wheel anywhere, or Ctrl+= / Ctrl+- / Ctrl+0 ----
  // Never so big that the layout gets narrower than 520 px: past that the
  // head and the belt would run off the right edge.
  readonly property real zoom: service ? Math.min(service.zoom, width / 520) : 1
  function zoomBy(d) { if (service) service.setZoom(zoom + d) }

  // ---- three kinds of surface (web-ux T12) ----
  // The band across the top holds the head and the belt; the open item is a
  // raised pane hanging under it, joined to its card like a folio tab; the
  // steps and the files sit in recessed trays inside the pane.
  function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
  readonly property color black: "#000000"
  readonly property color white: "#ffffff"
  readonly property color bandFill: mix(bg, ink, 0.05)
  readonly property color cardFill: mix(bg, black, 0.22)
  readonly property color paneFill: mix(bg, ink, 0.09)
  readonly property color trayFill: mix(bg, black, 0.18)
  readonly property color rowFill: mix(bg, ink, 0.06)
  readonly property color line: tint(ink, 0.13)

  title: "Do Everything Strap"
  implicitWidth: 1040
  implicitHeight: 660
  minimumSize: Qt.size(560, 380)
  color: Qt.rgba(bg.r, bg.g, bg.b, 1)

  onVisibleChanged: if (!visible) { dragStop(); helpOpen = false; findOpen = false; if (service) service.shown = false }

  Item {
    anchors.fill: parent
    id: keyRoot
    focus: true
    Keys.onPressed: function(e) { strapKeys.handle(e) }
    Keys.onReleased: function(e) { strapKeys.released(e) }
    StrapKeys { id: strapKeys; win: win }

    // Everything is laid out at 1/zoom of the window and drawn zoom times as
    // big, so the whole surface grows together and still fills the window.
    Item {
      id: stage
      width: win.width / win.zoom
      height: win.height / win.zoom
      scale: win.zoom
      transformOrigin: Item.TopLeft

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- the band: head, trouble, belt ----
        Rectangle {
          Layout.fillWidth: true
          implicitHeight: bandCol.implicitHeight + 12
          color: win.bandFill
          Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: win.line }

          ColumnLayout {
            id: bandCol
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
            spacing: 10

            RowLayout {
              Layout.fillWidth: true
              Layout.topMargin: 2
              // Above the belt, whose glow reaches up here: the buttons keep their clicks.
              z: 1
              spacing: 12
              Text {
                text: "DO EVERYTHING STRAP"; textFormat: Text.PlainText
                color: win.ink; font.family: win.family; font.pixelSize: 15; font.letterSpacing: 2.5; font.bold: true
              }
              Text {
                text: win.service ? win.service.openCount + " open · " + win.service.waitingCount + " your move" + (win.soonCount ? " · " + win.soonCount + " due by tomorrow" : "") + (win.service.laterCount ? " · " + win.service.laterCount + " later" : "") : ""
                Layout.fillWidth: true; elide: Text.ElideRight
                textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 12
              }
              Pill { visible: Math.abs(win.zoom - 1) > 0.001; label: Math.round(win.zoom * 100) + "%  ·  reset"; onClicked: win.service.setZoom(1) }
              Pill { label: "/  find"; onClicked: win.findOpen = true }
              // A click asks for a new card; a drag picks up what it is dropped on.
              Pill {
                id: agentPill
                agent: true; strong: true; label: "new"; grabs: true
                away: win.dragging
                onClicked: win.askNew()
                onPulled: function(x, y) { var p = agentPill.mapToItem(stage, x, y); win.dragTo(p.x, p.y) }
                onLetGo: if (win.dragging) win.dragEnd()
                onLost: win.dragStop()
              }
            }

            // ---- what you are about: one chip each, and the belt below shows its cards ----
            Item {
              visible: win.initiatives.length > 1
              Layout.fillWidth: true
              Layout.preferredHeight: 28
              z: 1
              ListView {
                id: iniStrip
                anchors { fill: parent; margins: -win.glowRoom; topMargin: -14; bottomMargin: -14 }
                leftMargin: win.glowRoom; rightMargin: win.glowRoom
                orientation: ListView.Horizontal
                spacing: 6
                clip: true
                model: win.initiatives
                currentIndex: win.iniAt
                delegate: Item {
                  id: iniSlot
                  required property var modelData
                  required property int index
                  readonly property bool picked: index === win.iniAt
                  readonly property bool lit: win.dragging ? win.dropId === modelData.id && modelData.id !== "" : picked && win.at === "inis"
                  readonly property Item box: iniChip
                  readonly property var cards: win.allItems.filter(function(it) { return !win.shut(it) && (modelData.id === "" || it.initiative === modelData.id) })
                  readonly property bool soon: cards.some(win.dueSoon)
                  width: iniChip.width; height: iniStrip.height
                  z: picked ? 1 : 0
                  Rectangle {
                    id: iniChip
                    y: 14
                    width: iniRow.implicitWidth + 22; height: 28; radius: 5
                    color: lit ? win.mix(win.paneFill, win.hot, 0.34) : picked ? win.paneFill : "transparent"
                    border.width: lit ? 2 : 1; border.color: lit ? win.phosphor : picked ? win.phosphorFaint : win.line
                    opacity: picked || lit ? 1 : win.dragging ? (cards.length && modelData.id ? 0.9 : 0.35) : win.at === "inis" ? win.backNear + 0.15 : win.backNear
                    Dim on opacity {}
                    // "All" is nobody's parent: only a picked initiative glows faintly above its cards.
                    Glow { lit: iniSlot.lit; kin: iniSlot.picked && modelData.id !== "" }
                    Row {
                      id: iniRow
                      anchors.centerIn: parent
                      spacing: 7
                      Text { text: modelData.name; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 11; font.bold: picked; anchors.verticalCenter: parent.verticalCenter }
                      Text { text: cards.length; textFormat: Text.PlainText; color: soon ? win.bad : cards.length ? win.hot : win.dim; font.family: win.family; font.pixelSize: 11; font.bold: soon; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { anchors.fill: parent; onClicked: win.pickInitiative(index, false) }
                  }
                }
              }
              MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: function(w) { win.wheelX(iniStrip, w) } }
            }

            Banner { text: win.service ? win.service.loadError : ""; Layout.fillWidth: true }
            Banner {
              Layout.fillWidth: true
              text: win.service && win.service.actionError ? win.service.actionError + "   (click to dismiss)" : ""
              onClicked: win.service.actionError = ""
            }

            // The belt sits on the band's floor, so the open card meets the
            // pane below it.
            Item {
              Layout.fillWidth: true
              Layout.preferredHeight: 132
              ListView {
                id: belt
                // Wider than its row by the reach of the glow, which would
                // otherwise be cut off at the first card and along the top.
                anchors { fill: parent; topMargin: -win.glowRoom; leftMargin: -14; rightMargin: -14 }
                leftMargin: 14; rightMargin: 14
                orientation: ListView.Horizontal
                spacing: 8
                clip: true
                model: win.items
                currentIndex: win.current
                highlightFollowsCurrentItem: true
                // The card is inside the delegate because a list sets its
                // delegates' own y, and the open card stands taller.
                delegate: Item {
                  id: slot
                  required property var modelData
                  required property int index
                  readonly property bool on: index === win.current
                  readonly property bool lit: win.dragging ? win.dropId === modelData.id : on && win.at === "belt"
                  readonly property Item box: cardBox
                  readonly property int nSteps: modelData.steps ? modelData.steps.length : 0
                  width: 214; height: belt.height
                  z: cardMouse.drag.active ? 2 : on ? 1 : 0
                 Rectangle {
                  id: cardBox
                  y: win.glowRoom + (on ? 0 : 4)
                  width: 214; height: on ? 132 : 124
                  radius: 6
                  color: on ? win.paneFill : win.cardFill
                  gradient: lit ? litCard : null
                  Gradient { id: litCard; GradientStop { position: 0; color: win.mix(win.paneFill, win.hot, 0.34) } GradientStop { position: 0.9; color: win.paneFill } }
                  border.width: lit ? 2 : 1
                  border.color: lit ? win.phosphor : on ? win.phosphorFaint : win.line
                  opacity: on || lit ? 1 : win.shut(modelData) || win.later(modelData) ? 0.35 : win.dragging ? 0.9 : win.at === "belt" ? win.backNear : win.backFar
                  Dim on opacity {}
                  Glow { lit: slot.lit; kin: slot.on }
                  // The open card's bottom corners are square, so it runs into the pane.
                  Rectangle { visible: on; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: parent.border.width; rightMargin: parent.border.width } height: 8; color: win.paneFill }
                  Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 3; radius: 2
                    color: modelData.status === "waiting" ? win.bad : on ? win.hot : "transparent" }
                  Column {
                    anchors { fill: parent; margins: 10; topMargin: 12 }
                    spacing: 4
                    Text { width: parent.width - 18; elide: Text.ElideRight; text: (win.iniName(modelData) || modelData.id) + " · " + win.statusWord(modelData.status); textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 10; font.letterSpacing: 1.2; font.capitalization: Font.AllUppercase }
                    Text { width: parent.width; text: modelData.title; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 13; font.bold: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Text { visible: nSteps > 0; text: (nSteps - win.openSteps(modelData)) + " of " + nSteps + " steps"; textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 11 }
                    Rectangle { visible: nSteps > 0; width: parent.width; height: 3; radius: 2; color: win.tint(win.ink, 0.12)
                      Rectangle { height: 3; radius: 2; color: win.hot; width: parent.width * (nSteps ? (nSteps - win.openSteps(modelData)) / nSteps : 0) } }
                  }
                  // Priority and difficulty, or "not rated": never a guessed middle.
                  Row {
                    anchors { left: parent.left; bottom: parent.bottom; leftMargin: 10; bottomMargin: on ? 18 : 9 }
                    spacing: 8
                    readonly property int pri: modelData.priority >= 1 && modelData.priority <= 3 ? modelData.priority : 0
                    readonly property int dif: modelData.difficulty >= 1 && modelData.difficulty <= 3 ? modelData.difficulty : 0
                    Rectangle {
                      width: priText.implicitWidth + 12; height: 17; radius: 4
                      anchors.verticalCenter: parent.verticalCenter
                      color: parent.pri === 1 ? win.hot : "transparent"
                      border.width: parent.pri === 1 ? 0 : 1
                      border.color: parent.pri ? win.tint(win.hot, parent.pri === 2 ? 0.8 : 0.4) : win.tint(win.ink, 0.2)
                      Text { id: priText; anchors.centerIn: parent; text: parent.parent.pri ? "P" + parent.parent.pri : "P –"; textFormat: Text.PlainText
                        color: parent.parent.pri === 1 ? win.bg : parent.parent.pri ? win.ink : win.dim; font.family: win.family; font.pixelSize: 10; font.bold: true }
                    }
                    Row {
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: 3
                      visible: parent.dif > 0
                      Repeater { model: 3
                        delegate: Rectangle { required property int index; width: 7; height: 7; radius: 4; anchors.verticalCenter: parent.verticalCenter
                          color: index < parent.parent.dif ? win.ink : "transparent"; border.width: 1; border.color: win.tint(win.ink, 0.5) } }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter
                      text: parent.dif ? ["easy", "medium", "hard"][parent.dif - 1] : parent.pri ? "difficulty –" : "not rated"
                      textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 10; font.italic: !parent.dif }
                  }
                  // When it is due, loud from the day before; else how long it has sat.
                  Rectangle {
                    readonly property bool soon: win.dueSoon(modelData)
                    visible: dueText.text !== "" && !win.shut(modelData)
                    anchors { right: parent.right; bottom: parent.bottom; rightMargin: 10; bottomMargin: on ? 18 : 9 }
                    width: dueText.implicitWidth + (soon ? 12 : 0); height: 17; radius: 4
                    color: soon ? win.bad : "transparent"
                    Text { id: dueText; anchors.centerIn: parent; text: win.later(modelData) ? win.startWord(modelData) : win.dueWord(modelData) || win.startWord(modelData) || win.ageWord(modelData); textFormat: Text.PlainText
                      color: parent.soon ? win.bg : modelData.due || modelData.from ? win.ink : win.dim; font.family: win.family; font.pixelSize: 10; font.bold: parent.soon }
                  }
                  Text { visible: index < 9; anchors { right: parent.right; top: parent.top; rightMargin: 10; topMargin: 10 } text: index + 1; textFormat: Text.PlainText; color: lit ? win.hot : win.dim; font.family: win.family; font.pixelSize: 11; font.bold: true }
                  // A click opens the card; a pull sideways moves it along the belt.
                  MouseArea {
                    id: cardMouse
                    property bool pulled: false
                    anchors.fill: parent
                    preventStealing: true
                    drag { target: win.shut(modelData) ? null : cardBox; axis: Drag.XAxis; threshold: 10 }
                    onPressed: pulled = false
                    onPositionChanged: if (drag.active) pulled = true
                    onReleased: {
                      var to = Math.round((slot.x + cardBox.x) / (slot.width + belt.spacing))
                      cardBox.x = 0
                      if (pulled) { win.select(index); win.place(modelData, win.items, to) }
                    }
                    onCanceled: cardBox.x = 0
                    onClicked: if (!pulled) win.select(index)
                  }
                 }
                }
              }
              MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: function(w) { win.wheelX(belt, w) } }
            }
          }
        }

        // ---- the pane: the open item, raised, hanging under the band ----
        Rectangle {
          id: pane
          Layout.fillWidth: true
          Layout.fillHeight: true
          Layout.leftMargin: 14
          Layout.rightMargin: 14
          radius: 8
          color: win.paneFill
          // Square top corners: the pane hangs from the band.
          Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 10; color: win.paneFill }
          Rectangle { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: 3; color: win.hot }

          Text {
            visible: !win.item
            anchors.centerIn: parent
              text: win.ini.id === "" ? "Nothing on the strap. Agents put things here; press Shift+A to ask one."
                : "Nothing open for " + win.ini.name + ". Press Shift+A and an agent will add it here." + (win.ini.about ? "\n\n" + win.ini.about : "")
              horizontalAlignment: Text.AlignHCenter; width: Math.min(parent.width - 40, 560); wrapMode: Text.Wrap
            textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 13
          }

          Flickable {
            id: paneScroll
            visible: !!win.item
            // The sides are the glow's room, so it is not cut off at the trays.
            anchors { fill: parent; topMargin: 16; bottomMargin: 16; leftMargin: 4 }
            contentWidth: width
            contentHeight: card.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
              id: card
              x: 16
              width: paneScroll.width - 32
              spacing: 12

              Text { visible: win.selectionLost; Layout.fillWidth: true; text: "The item you had open was taken off the strap; this is the first one."; textFormat: Text.PlainText; color: win.bad; font.family: win.family; font.pixelSize: 12 }

              RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: win.item ? win.item.title : ""; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 20; font.bold: true; wrapMode: Text.Wrap }
                Pill { visible: !!win.item && !win.shut(win.item); label: "not doing this"; onClicked: { win.zone = "belt"; win.refuseLit() } }
                // An item with open steps is not closed by one click: its steps
                // would vanish from the count while still undone.
                Pill {
                  readonly property int open: win.openSteps(win.item)
                  label: !win.item ? "" : win.shut(win.item) ? "reopen" : open > 0 ? open + (open === 1 ? " step open" : " steps open") : "done"
                  quiet: open > 0 && win.item && !win.shut(win.item)
                  onClicked: if (!quiet) win.mark(win.item, win.shut(win.item) ? "open" : "done")
                }
              }
              Text { text: win.item ? win.item.id + (win.iniName(win.item) ? " · " + win.iniName(win.item) : "") + " · added by " + win.item.by + (win.item.project ? " · " + win.item.project.replace(/^\/home\/[^/]+/, "~") : "") : ""; textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 11 }

              Field { label: "WHEN"; body: win.whenLine(win.item); loud: !!win.item && win.dueSoon(win.item) }
              Field { label: "WHY"; body: win.item ? win.item.why : "" }
              Field { label: "DONE WHEN"; body: win.item ? win.item.done_when : "" }
              // Why it is on the list at all: your words, or why no agent can do it.
              Field { visible: !!win.item && !!win.item.asked; label: "YOU SAID"; body: win.item && win.item.asked ? "“" + win.item.asked + "”" : "" }
              Field { visible: !!win.item && !!win.item.needs_them; label: "WHY YOU"; body: win.item && win.item.needs_them ? win.item.needs_them : "" }

              Field { visible: !!win.item && !win.item.handoff && !win.shut(win.item); label: "HANDOFF"; body: "none written yet, so an agent that picks this up starts from the card alone" }

              // ---- the steps tray: a thin belt of its own, and the picked step under it ----
              Tray {
                id: stepsTray
                visible: win.item && win.item.steps.length > 0
                Layout.fillWidth: true
                Layout.topMargin: 4
                heading: "STEPS"
                note: win.item ? (win.item.steps.length - win.openSteps(win.item)) + " of " + win.item.steps.length + " done" : ""
                Item {
                  Layout.fillWidth: true
                  implicitHeight: 34
                  ListView {
                    id: stepStrip
                    anchors { fill: parent; margins: -win.glowRoom }
                    leftMargin: win.glowRoom; rightMargin: win.glowRoom
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    model: win.item ? win.item.steps : []
                    currentIndex: win.stepIndex
                    delegate: Item {
                     id: stepSlot
                     required property var modelData
                     required property int index
                     readonly property bool done: win.shut(modelData)
                     readonly property bool dropped: modelData.status === "dropped"
                     readonly property bool picked: win.step !== null && modelData.id === win.step.id
                     readonly property bool lit: win.dragging ? win.dropId === modelData.id : picked && win.at === "steps"
                     readonly property Item box: chip
                     readonly property int nFiles: modelData.artifacts.length
                     width: chip.width; height: stepStrip.height
                     z: picked ? 1 : 0
                     Rectangle {
                      id: chip
                      y: win.glowRoom
                      width: Math.min(300, stepRow.implicitWidth + 20); height: 34; radius: 17
                      color: lit ? win.mix(win.paneFill, win.hot, 0.24) : picked ? win.paneFill : win.mix(win.trayFill, win.ink, done ? 0.02 : 0.06)
                      border.width: lit ? 2 : 1; border.color: lit ? win.phosphor : picked && win.at === "files" ? win.phosphorFaint : picked ? win.tint(win.hot, 0.5) : win.line
                      opacity: picked || lit ? 1 : win.dragging ? (done ? 0.35 : 0.9) : win.at === "steps" ? win.backNear : win.backFar
                      Dim on opacity {}
                      Glow { lit: stepSlot.lit; kin: stepSlot.picked && win.at === "files" }
                      MouseArea { anchors.fill: parent; onClicked: win.lightStep(index) }
                      Row {
                        id: stepRow
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Rectangle { width: 15; height: 15; radius: 3; anchors.verticalCenter: parent.verticalCenter
                          color: done ? win.hot : "transparent"; border.width: 1; border.color: done ? win.hot : win.dim
                          Text { anchors.centerIn: parent; visible: done; text: dropped ? "–" : "✓"; textFormat: Text.PlainText; color: win.bg; font.pixelSize: 10; font.bold: true }
                          MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: win.mark(modelData, done ? "open" : "done") } }
                        Text { width: Math.min(implicitWidth, 200); anchors.verticalCenter: parent.verticalCenter; text: modelData.title; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 12; font.strikeout: done; elide: Text.ElideRight }
                        Text { visible: nFiles > 0; anchors.verticalCenter: parent.verticalCenter; text: nFiles + (nFiles === 1 ? " file" : " files"); textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 10 }
                      }
                     }
                    }
                  }
                  MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: function(w) { win.wheelX(stepStrip, w) } }
                }
                // The picked step's own reason and finish line.
                Rectangle {
                  id: stepDetail
                  visible: !!win.step
                  Layout.fillWidth: true
                  implicitHeight: stepBox.implicitHeight + 20
                  radius: 6
                  color: win.paneFill
                  border.width: 1; border.color: win.at === "steps" ? win.phosphorFaint : win.tint(win.hot, 0.3)
                  ColumnLayout {
                    id: stepBox
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                    spacing: 6
                    Text { Layout.fillWidth: true; text: win.step ? win.step.id + "  " + win.step.title : ""; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 14; font.bold: true; wrapMode: Text.Wrap }
                    Field { visible: !!win.step && !!(win.step.due || win.step.expects); label: "WHEN"; body: win.whenLine(win.step); loud: !!win.step && win.dueSoon(win.step) }
                    Field { label: "WHY"; body: win.step ? win.step.why : "" }
                    Field { label: "DONE WHEN"; body: win.step ? win.step.done_when : "" }
                  }
                }
              }

              // ---- the files tray: the item's own, then the step on show ----
              Tray {
                visible: fileRows.count > 0
                Layout.fillWidth: true
                heading: "FILES"
                note: fileRows.count + (fileRows.count === 1 ? " file" : " files") + (win.step && win.step.artifacts.length ? " · this item and " + win.step.title : "")
                Repeater {
                  id: fileRows
                  model: win.files
                  delegate: ArtifactRow {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    art: modelData.art; from: modelData.from; service: win.service
                    lit: win.at === "files" && index === win.fileAt
                  }
                }
              }
              Item { implicitHeight: 10 }
            }
          }
        }

        // The foot: what the keys do where the light is now, or what one just did.
        RowLayout {
          Layout.fillWidth: true
          Layout.leftMargin: 16
          Layout.rightMargin: 16
          Layout.topMargin: 5
          Layout.bottomMargin: 6
          spacing: 12
          Text {
            Layout.fillWidth: true
            text: win.said || (win.dragging ? "Let go to pick it up   ·   Wait over an initiative or a card to open it   ·   Esc  put it back" : agentPill.hovered ? "Click for a new card, or drag it onto an initiative, a card or a step to pick that up" : win.footLine)
            textFormat: Text.PlainText; color: win.said ? win.hot : win.dim; font.family: win.family; font.pixelSize: 11; elide: Text.ElideRight
          }
          Pill { label: "F1  all keys"; onClicked: win.helpOpen = true }
        }
      }

      // The agent in your hand. The letters are the pointer. Over something a
      // drop would pick up, the light in the A's doorway jumps to that thing's
      // corner and sews it to the words about it, which hang still beside it.
      Item {
        id: hand
        anchors.fill: parent
        visible: win.dragging
        readonly property real size: 2.2
        readonly property real gap: 38
        property point at
        property point light
        property point words
        property var trail: []
        property string over: ""
        property bool sure: false
        property real sewn: 0
        property real clock: 0
        // The end of the thread on the words' side.
        readonly property point knot: Qt.point(Math.max(tip.x, Math.min(light.x, tip.x + tip.width)), Math.max(tip.y, Math.min(light.y, tip.y + tip.height)))
        onVisibleChanged: { trail = []; over = ""; sewn = 0; sure = false; if (visible) step(0) }
        function near(from, to, k, dt) { var f = 1 - Math.exp(-k * dt); return Qt.point(from.x + (to.x - from.x) * f, from.y + (to.y - from.y) * f) }
        function step(dt) {
          var w = 18.5 * size, h = 16 * size, first = !trail.length
          clock += dt
          at = Qt.point(win.dragAt.x - w * 0.5, win.dragAt.y - h * 0.94)
          trail = [at].concat(trail).slice(0, 7)
          var d = win.drop, spot = d && d.over ? win.boxOf(d.over) : null
          var home = Qt.point(at.x + 6.66 * size, at.y + 13.76 * size)
          if (!spot) { over = ""; sure = false; sewn = 0; light = first ? home : near(light, home, 26, dt); return }
          var fresh = over === "", moved = over !== d.over
          over = d.over; sure = !!d.id
          if (moved) sewn = 0
          // The words go below what they are about, or above where there is no room.
          var below = spot.y + spot.h + gap + tip.height < height - 8
          var right = spot.x + spot.w + gap + tip.width < width - 10
          var x = right ? spot.x + spot.w + gap : spot.x - gap - tip.width
          x = Math.max(8, Math.min(x, width - tip.width - 8))
          var y = below ? spot.y + spot.h + gap * 0.8 : spot.y - gap * 0.8 - tip.height
          words = fresh ? Qt.point(x, y) : near(words, Qt.point(x, y), 24, dt)
          var corner = Qt.point(right ? spot.x + spot.w : spot.x, below ? spot.y + spot.h : spot.y)
          light = near(light, sure ? corner : home, 26, dt)
          if (sure && Math.abs(light.x - corner.x) + Math.abs(light.y - corner.y) < 8) sewn = Math.min(1, sewn + dt / 0.16)
        }
        // The letters are the pointer, so the arrow goes wherever the hand does.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.BlankCursor }
        FrameAnimation { running: win.dragging; onTriggered: hand.step(Math.min(0.05, frameTime)) }

        // The thread: corner to corner, with a bead of light running along it.
        Item {
          visible: tip.visible && hand.sewn > 0
          x: hand.light.x; y: hand.light.y
          readonly property real dx: hand.knot.x - hand.light.x
          readonly property real dy: hand.knot.y - hand.light.y
          readonly property real reach: Math.sqrt(dx * dx + dy * dy) * hand.sewn
          rotation: Math.atan2(dy, dx) * 180 / Math.PI
          transformOrigin: Item.TopLeft
          RectangularShadow { x: 0; y: -2; width: parent.reach; height: 4; radius: 2; color: win.phosphor; blur: 18; spread: 4 }
          Rectangle { x: 0; y: -2; width: parent.reach; height: 4; radius: 2; color: win.phosphor }
          Rectangle { x: 0; y: -0.75; width: parent.reach; height: 1.5; color: win.mix(win.phosphor, win.white, 0.75) }
          Rectangle { visible: hand.sewn === 1; width: 9; height: 5; radius: 2.5; y: -2.5; x: (parent.reach - 9) * ((hand.clock * 1.3) % 1); color: "#ffffff" }
        }
        Rectangle {
          id: tip
          visible: hand.over !== "" && !!win.drop
          x: hand.words.x; y: hand.words.y; z: -1
          width: tipCol.width + 28; height: tipCol.implicitHeight + 20; radius: 8
          color: win.mix(win.bg, win.black, 0.45)
          border.width: hand.sure ? 1.5 : 1; border.color: hand.sure ? win.phosphor : win.tint(win.ink, 0.3)
          Glow { kin: hand.sure }
          Column {
            id: tipCol
            x: 14; y: 10
            width: Math.min(330, Math.max(tipHead.implicitWidth, tipTitle.implicitWidth, tipLines.implicitWidth))
            spacing: 3
            Text { id: tipHead; visible: text !== ""; text: win.tag.head; textFormat: Text.PlainText; color: win.hot; font.family: win.family; font.pixelSize: 10; font.letterSpacing: 1.4; font.bold: true }
            Text { id: tipTitle; width: parent.width; text: win.tag.title; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 13; font.bold: hand.sure; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
            Column {
              id: tipLines
              spacing: 3
              Repeater {
                model: win.tag.lines
                delegate: Row {
                  required property var modelData
                  spacing: 8
                  Text { width: 56; text: modelData[0]; textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 11 }
                  Text { width: Math.min(266, implicitWidth); text: modelData[1]; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 11; elide: modelData[0] === "opens in" ? Text.ElideLeft : Text.ElideRight }
                }
              }
            }
          }
        }
        // Where the hand has just been.
        Repeater {
          model: 3
          delegate: AgentMark {
            required property int index
            readonly property var was: hand.trail[Math.min(hand.trail.length - 1, (index + 1) * 2)] || hand.at
            x: was.x; y: was.y; scale: hand.size; transformOrigin: Item.TopLeft
            ink: win.phosphor; light: win.phosphor
            opacity: Math.min(1, (Math.abs(was.x - hand.at.x) + Math.abs(was.y - hand.at.y)) / 40) * (0.2 - index * 0.06)
          }
        }
        Item {
          x: hand.at.x - 24; y: hand.at.y - 24
          width: 18.5 * hand.size + 48; height: 16 * hand.size + 48
          layer.enabled: true
          layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 22 }
          opacity: hand.sure ? 0.95 : 0.4
          AgentMark { x: 24; y: 24; scale: hand.size; transformOrigin: Item.TopLeft; ink: win.phosphor; light: win.phosphor }
        }
        AgentMark { x: hand.at.x; y: hand.at.y; scale: hand.size; transformOrigin: Item.TopLeft; light: "transparent" }
        // The light out of the doorway.
        Rectangle {
          id: chip
          readonly property bool off: hand.sure && hand.sewn > 0
          width: off ? 12 : 3.2 * hand.size; height: off ? 15 : 4.48 * hand.size
          x: hand.light.x - width / 2; y: hand.light.y - height / 2
          color: off ? win.mix(win.phosphor, win.white, 0.45) : win.phosphor
          RectangularShadow { z: -1; anchors.fill: parent; color: win.phosphor; blur: chip.off ? 26 : 10; spread: chip.off ? 7 : 1 }
        }
      }

      KeyHelp { id: keyHelp; anchors.fill: parent; visible: win.helpOpen; win: win; rows: strapKeys.rows; found: win.helpFound }
      StrapFind { id: findPage; anchors.fill: parent; visible: win.findOpen; win: win; keys: strapKeys }
    }

    // Ctrl+wheel resizes everything, wherever the pointer is. Without Ctrl the
    // wheel goes to the strip or pane under the pointer. A handler and not a
    // MouseArea: an area up here would own the cursor for the whole window.
    Item {
      anchors.fill: parent
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        acceptedModifiers: Qt.ControlModifier
        onWheel: function(w) { if (w.angleDelta.y !== 0) win.zoomBy(w.angleDelta.y > 0 ? 0.1 : -0.1) }
      }
    }
  }

  readonly property string footLine: {
    if (at === "inis") return "←  →  initiative   ·   ↓  its cards   ·   Ctrl ← →  move it" + (ini.id ? "   ·   A  pickup" : "") + "   ·   Shift+A  an agent to add to " + (ini.id ? ini.name : "the strap")
    if (!item) return "Shift+A  open an agent to add a card   ·   Esc  hide"
    var out = ["←  →  " + (at === "belt" || !step ? "card" : "step")]
    if (at === "belt") {
      if (step || files.length) out.push("↓  " + (step ? "steps" : "files"))
      out.push("Space  " + (shut(item) ? "reopen" : openSteps(item) ? "go to the next open step" : "done"))
    } else if (at === "steps" && step) {
      out.push(files.length ? "↑  card   ·   ↓  files" : "↑  card")
      out.push("Space  " + (shut(step) ? "reopen" : "tick, then the next"))
    } else {
      out.push("↑  ↓  file")
      out.push("C  copy path")
    }
    if (at !== "files" && !shut(at === "steps" && step ? step : item)) out.push("A  pickup")
    if (fileHere) out.push("Enter  " + (fileHere.url ? "open " : "read ") + fileHere.label)
    return out.join("   ·   ")
  }

  // ---- the phosphor ----
  // Full on the lit thing, faint on the card and step it belongs to. Lights
  // at once and fades behind the light as it moves on, like a tube. It sits
  // behind its parent, so the parent's own fill keeps text readable.
  readonly property int glowRoom: 26  // blur + spread, and a little
  // The theme's accent at tube brightness: same hue, more colour, full value.
  readonly property color phosphor: hot.hsvHue < 0 ? Qt.hsva(0, 0, 1, 1) : Qt.hsva(hot.hsvHue, Math.min(1, hot.hsvSaturation * 1.8), 1, 1)
  readonly property color phosphorFaint: tint(phosphor, 0.42)
  // What is neither lit nor a parent of it steps back: less in the row the
  // light is in, where it goes next, and more elsewhere.
  readonly property real backNear: 0.62
  readonly property real backFar: 0.45
  component Dim: Behavior { NumberAnimation { duration: 160 } }
  component Glow: Item {
    id: glow
    property bool lit: false
    property bool kin: false
    anchors.fill: parent
    z: -1
    opacity: 0
    visible: opacity > 0
    states: [
      State { name: "lit"; when: glow.lit; PropertyChanges { glow.opacity: 1 } },
      State { name: "kin"; when: glow.kin; PropertyChanges { glow.opacity: 0.3 } }
    ]
    transitions: [
      Transition { from: "lit"; NumberAnimation { property: "opacity"; duration: 450; easing.type: Easing.OutQuad } },
      Transition { from: "kin"; to: ""; NumberAnimation { property: "opacity"; duration: 450; easing.type: Easing.OutQuad } }
    ]
    RectangularShadow { anchors.fill: parent; radius: glow.parent.radius; color: win.tint(win.phosphor, 0.75); blur: 20; spread: 4 }
    RectangularShadow { anchors.fill: parent; radius: glow.parent.radius; color: win.phosphor; blur: 8; spread: 2 }
  }

  // A recessed tray inside the pane: a heading row, then whatever it holds.
  component Tray: Rectangle {
    id: tray
    property string heading
    property string note
    default property alias content: trayCol.data
    implicitHeight: trayCol.implicitHeight + 20
    radius: 8
    color: win.trayFill
    border.width: 1; border.color: win.tint(win.ink, 0.07)
    ColumnLayout {
      id: trayCol
      anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
      spacing: 8
      RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Text { text: tray.heading; textFormat: Text.PlainText; color: win.hot; font.family: win.family; font.pixelSize: 10; font.letterSpacing: 1.4; font.bold: true }
        Text { Layout.fillWidth: true; text: tray.note; textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 10; elide: Text.ElideRight }
      }
    }
  }

  component Banner: Rectangle {
    id: banner
    property string text: ""
    signal clicked()
    visible: text !== ""
    implicitHeight: visible ? bannerText.implicitHeight + 14 : 0
    radius: 5
    color: win.tint(win.bad, 0.18)
    border.width: 1; border.color: win.bad
    Text { id: bannerText; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
      text: banner.text; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 12; wrapMode: Text.Wrap }
    MouseArea { anchors.fill: parent; onClicked: banner.clicked() }
  }

  component Field: RowLayout {
    property string label
    property string body
    property bool loud: false
    Layout.fillWidth: true
    spacing: 14
    Text { Layout.preferredWidth: 86; Layout.alignment: Qt.AlignTop; text: label; textFormat: Text.PlainText; color: win.hot; font.family: win.family; font.pixelSize: 10; font.letterSpacing: 1.4; font.bold: true; topPadding: 3 }
    Text { Layout.fillWidth: true; text: body; textFormat: Text.PlainText; color: loud ? win.bad : win.ink; font.bold: loud; font.family: win.family; font.pixelSize: 14; wrapMode: Text.Wrap; lineHeight: 1.25 }
  }

  // The sign for an agent, on every button that opens one: an A and a G that
  // share a leg, with a cursor in the A's doorway. On a filled button the sign
  // is one colour, so a gap round the cursor keeps it apart from the legs.
  // docs/img/agent.svg is the same shape.
  component AgentMark: Item {
    id: mark
    property bool filled: false
    property color ink: filled ? win.bg : win.ink
    property color light: filled ? "transparent" : win.hot
    implicitWidth: 18.5; implicitHeight: 16
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeWidth: -1; fillColor: mark.ink
        PathSvg { path: mark.filled ? "M18.50 0.00 L4.39 0.00 L0.00 16.00 L3.48 16.00 L4.10 13.77 L4.10 10.56 L4.98 10.56 L6.66 4.43 L8.34 10.56 L9.22 10.56 L9.22 13.77 L9.54 14.94 L9.54 16.00 L18.50 16.00 L18.50 7.36 L12.42 7.36 L12.42 10.40 L15.14 10.40 L15.14 12.64 L12.39 12.64 L9.85 3.36 L18.50 3.36 Z M5.06 11.52 L5.06 16.00 L8.26 16.00 L8.26 11.52 Z"
          : "M18.50 0.00 L4.39 0.00 L0.00 16.00 L3.48 16.00 L6.66 4.43 L9.54 14.94 L9.54 16.00 L18.50 16.00 L18.50 7.36 L12.42 7.36 L12.42 10.40 L15.14 10.40 L15.14 12.64 L12.39 12.64 L9.85 3.36 L18.50 3.36 Z" }
      }
      ShapePath {
        strokeWidth: -1; fillColor: mark.light
        PathSvg { path: "M8.26 11.52 L8.26 16.00 L5.06 16.00 L5.06 11.52 Z" }
      }
    }
  }

  component Pill: Rectangle {
    id: pill
    property string label
    property bool agent: false
    property bool strong: false
    property bool quiet: false
    // Can be dragged off its place: pulled while it is, letGo at the end.
    property bool grabs: false
    // Its letters are out in your hand.
    property bool away: false
    readonly property bool hovered: pillMouse.containsMouse
    signal clicked()
    signal pulled(real x, real y)
    signal letGo()
    signal lost()
    implicitWidth: pillRow.implicitWidth + 24
    implicitHeight: 28
    radius: 14
    opacity: quiet ? 0.55 : 1
    color: away ? "transparent" : strong ? win.hot : (pillMouse.containsMouse && !quiet ? win.tint(win.ink, 0.14) : win.tint(win.ink, 0.07))
    border.width: 1
    border.color: strong ? win.hot : win.tint(win.ink, 0.22)
    Row {
      id: pillRow
      anchors.centerIn: parent
      spacing: 7
      AgentMark { visible: pill.agent; opacity: pill.away ? 0 : 1; anchors.verticalCenter: parent.verticalCenter; filled: pill.strong }
      Text { anchors.verticalCenter: parent.verticalCenter; text: pill.label; textFormat: Text.PlainText; color: pill.away ? win.hot : pill.strong ? win.bg : win.ink; font.family: win.family; font.pixelSize: 12; font.bold: pill.strong }
    }
    MouseArea {
      id: pillMouse
      property point from
      property bool away: false
      anchors.fill: parent
      hoverEnabled: true
      preventStealing: pill.grabs
      cursorShape: pill.quiet ? Qt.ArrowCursor : pill.grabs ? (win.dragging ? Qt.BlankCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
      onPressed: function(m) { from = Qt.point(m.x, m.y); away = false }
      onPositionChanged: function(m) {
        if (!pill.grabs || !pressed) return
        if (!away && Math.abs(m.x - from.x) + Math.abs(m.y - from.y) < 10) return
        // Put back with Esc, it stays back until the button is pressed again.
        if (away && !win.dragging) return
        away = true
        pill.pulled(m.x, m.y)
      }
      onReleased: if (away) pill.letGo()
      onCanceled: { away = false; pill.lost() }
      onClicked: if (!away) pill.clicked()
    }
  }

  component ArtifactRow: Rectangle {
    id: row
    property var art
    property string from
    property var service
    property bool lit: false
    implicitHeight: 40
    radius: 5
    z: lit ? 1 : 0
    opacity: lit ? 1 : win.at === "files" ? win.backNear : win.at === "steps" ? win.backFar : 0.8
    Dim on opacity {}
    color: lit ? win.mix(win.rowFill, win.hot, 0.24) : art && art.primary ? win.mix(win.rowFill, win.hot, 0.10) : win.rowFill
    border.width: lit ? 2 : art && art.primary ? 1 : 0
    border.color: lit ? win.phosphor : win.tint(win.hot, 0.5)
    Glow { lit: row.lit }
    RowLayout {
      anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
      spacing: 8
      Text { text: row.art ? row.art.kind.toUpperCase() : ""; textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 9; font.letterSpacing: 1; Layout.preferredWidth: 58 }
      Text { Layout.fillWidth: true; text: (row.art ? row.art.label : "") + (row.from ? "   · " + row.from : ""); textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 13; elide: Text.ElideRight }
      Pill { label: row.art && row.art.url ? "open" : "read"; onClicked: row.service.open(row.art) }
      // Drag: a small window holding the file (ripdrag), to drag into a
      // browser's upload slot or any app. It closes after the drop.
      Pill { visible: !!(row.art && row.art.path); label: "⇱ drag"; onClicked: row.service.drag(row.art) }
      Pill { label: "path"; onClicked: row.service.copyPath(row.art) }
    }
  }
}
