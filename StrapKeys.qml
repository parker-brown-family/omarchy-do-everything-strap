import QtQuick

// Every key the strap window answers, once. The same rows run the keys and
// draw the F1 page (KeyHelp.qml), so the help cannot drift from what works.
//
// A row: group (heading on the F1 page), show (key caps), says, and how it
// matches: keys (Qt key codes; none = shown only, handled elsewhere), ctrl,
// shift (left out = either), repeat (acts again while held), run(event).
QtObject {
  id: root
  required property var win

  readonly property var rows: [
    { group: "Move", show: ["←", "→"], says: "Along the row you are in: initiatives, cards or steps", repeat: true, keys: [Qt.Key_Left, Qt.Key_H], shift: false, run: function() { win.moveAlong(-1) } },
    { keys: [Qt.Key_Right, Qt.Key_L], shift: false, repeat: true, run: function() { win.moveAlong(1) } },
    { group: "Move", show: ["↓", "↑"], says: "The next section: initiatives, cards, steps, files. In the files, the next file", repeat: true, keys: [Qt.Key_Down, Qt.Key_J], run: function() { win.moveDown() } },
    { keys: [Qt.Key_Up, Qt.Key_K], repeat: true, run: function() { win.moveUp() } },
    { group: "Move", show: ["Shift", "←", "→"], says: "The card before or after, from anywhere", repeat: true, keys: [Qt.Key_Left, Qt.Key_H], shift: true, run: function() { win.moveCard(-1) } },
    { keys: [Qt.Key_Right, Qt.Key_L], shift: true, repeat: true, run: function() { win.moveCard(1) } },
    { group: "Move", show: ["[", "]"], says: "The initiative before or after, from anywhere", repeat: true, keys: [Qt.Key_BracketLeft], run: function() { win.moveInitiative(-1) } },
    { keys: [Qt.Key_BracketRight], repeat: true, run: function() { win.moveInitiative(1) } },
    { group: "Move", show: ["0"], says: "All the cards again, whatever the initiative", keys: [Qt.Key_0], run: function() { win.pickInitiative(0, false) } },
    { group: "Move", show: ["Tab"], says: "Jump: cards, steps, files, initiatives. Shift+Tab goes back", keys: [Qt.Key_Tab], shift: false, run: function() { win.jump(1) } },
    { keys: [Qt.Key_Backtab, Qt.Key_Tab], run: function() { win.jump(-1) } },
    { group: "Move", show: ["1", "–", "9"], says: "Open the card with that number", keys: [Qt.Key_1, Qt.Key_2, Qt.Key_3, Qt.Key_4, Qt.Key_5, Qt.Key_6, Qt.Key_7, Qt.Key_8, Qt.Key_9], run: function(e) { win.select(e.key - Qt.Key_1) } },
    { group: "Move", show: ["N"], says: "The next card that is your move", keys: [Qt.Key_N], run: function() { win.nextYourMove() } },
    { group: "Move", show: ["Home", "End"], says: "The first card, the last card", keys: [Qt.Key_Home], run: function() { win.select(0) } },
    { keys: [Qt.Key_End], run: function() { win.select(win.items.length - 1) } },
    { group: "Move", show: ["PgUp", "PgDn"], says: "Scroll the open card", repeat: true, keys: [Qt.Key_PageUp], run: function() { win.scrollPane(-0.8) } },
    { keys: [Qt.Key_PageDown], repeat: true, run: function() { win.scrollPane(0.8) } },

    { group: "Do", show: ["/"], says: "Find anything: initiatives, cards, steps, files. Enter goes to it, Ctrl+Enter opens its document. Ctrl+F works too", keys: [Qt.Key_Slash], run: function() { win.findOpen = true } },
    { keys: [Qt.Key_F], ctrl: true, run: function() { win.findOpen = true } },
    { group: "Do", show: ["Space"], says: "Tick what is lit and go to the next one. On a ticked one, reopen it", keys: [Qt.Key_Space, Qt.Key_X], run: function() { win.tickLit() } },
    { group: "Do", show: ["Delete"], says: "Not doing this: turn down the lit card or step. The agent that asked is told", keys: [Qt.Key_Delete, Qt.Key_Backspace], run: function() { win.refuseLit() } },
    { group: "Do", show: ["Ctrl", "←", "→"], says: "Move the lit card, step or initiative along its row. It stays where you put it", ctrl: true, repeat: true, keys: [Qt.Key_Left, Qt.Key_H], run: function() { win.moveLit(-1) } },
    { keys: [Qt.Key_Right, Qt.Key_L], ctrl: true, repeat: true, run: function() { win.moveLit(1) } },
    { group: "Do", show: ["U"], says: "Undo the last tick, no or move", keys: [Qt.Key_U], run: function() { win.undo() } },
    { group: "Do", show: ["Enter"], says: "Read the lit file, or the main file of what is lit. Ctrl+Enter does too", keys: [Qt.Key_Return, Qt.Key_Enter], run: function() { win.withFile("open") } },
    { keys: [Qt.Key_Return, Qt.Key_Enter], ctrl: true, run: function() { win.withFile("open") } },
    { group: "Do", show: ["C"], says: "Copy the file's path", keys: [Qt.Key_C], shift: false, run: function() { win.withFile("copyPath") } },
    { group: "Do", show: ["Shift", "C"], says: "Copy the file itself, to paste into an app", keys: [Qt.Key_C], shift: true, run: function() { win.withFile("copyFile") } },
    { group: "Do", show: ["D"], says: "Open the small drag window. The drag needs the mouse", keys: [Qt.Key_D], run: function() { win.withFile("drag") } },
    { group: "Do", show: ["A"], says: "Pickup: an agent opens in the folder of what is lit, reads its handoff and starts. An initiative, a card or a step. Dragging the agent button onto one does the same", keys: [Qt.Key_A], shift: false, run: function() { win.pickupLit() } },
    { group: "Do", show: ["Shift", "A"], says: "New: an agent to add a card, to the initiative you have picked. + works too, and so does a click on the agent button", keys: [Qt.Key_A], shift: true, run: function() { win.askNew() } },
    { keys: [Qt.Key_Plus, Qt.Key_Equal], run: function() { win.askNew() } },
    { group: "Do", show: ["Q"], says: "Ask: an agent that knows this card and waits for your question", keys: [Qt.Key_Q], run: function() { if (win.item) win.service.ask(win.item.id) } },

    { group: "Window", show: ["F1"], says: "This page. Start typing to filter it; Enter does the top row. ? works too", keys: [Qt.Key_F1, Qt.Key_Question], run: function() { win.helpOpen = true } },
    { group: "Window", show: ["Ctrl", "+"], says: "Bigger. Ctrl+wheel works too", ctrl: true, repeat: true, keys: [Qt.Key_Equal, Qt.Key_Plus], run: function() { win.zoomBy(0.1) } },
    { group: "Window", show: ["Ctrl", "−"], says: "Smaller", ctrl: true, repeat: true, keys: [Qt.Key_Minus], run: function() { win.zoomBy(-0.1) } },
    { group: "Window", show: ["Ctrl", "0"], says: "Normal size", ctrl: true, keys: [Qt.Key_0], run: function() { win.service.setZoom(1) } },
    { group: "Window", show: ["Esc"], says: "Hide the strap", keys: [Qt.Key_Escape], run: function() { win.service.shown = false } },
    { group: "Window", show: ["Super", "D"], says: "Bring the strap here from anywhere, or hide it", keys: [] }
  ]

  // Fuzzy filter for the F1 page. Every word typed must appear in a row's key
  // caps, its words or its heading, in order with gaps allowed ("cpy pth"
  // finds "Copy the file's path"). Whole words and word starts rank first.
  function score(word, hay) {
    var at = hay.indexOf(word)
    if (at >= 0) return 100 + (at === 0 || hay[at - 1] === " " ? 50 : 0) - at * 0.01
    var s = 0, j = 0, run = 0
    for (var i = 0; i < hay.length && j < word.length; i++) {
      if (hay[i] !== word[j]) { run = 0; continue }
      run++; s += 1 + run + (i === 0 || hay[i - 1] === " " ? 3 : 0); j++
    }
    return j === word.length ? s : -1
  }
  function matches(query) {
    var words = query.toLowerCase().split(/\s+/).filter(function(w) { return w })
    var out = []
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (!r.group) continue
      var hay = (r.show.join(" ") + " " + r.says + " " + r.group).toLowerCase(), total = 0
      for (var k = 0; k < words.length && total >= 0; k++) { var w = score(words[k], hay); total = w < 0 ? -1 : total + w }
      if (total >= 0) out.push({ row: r, s: total, i: i })
    }
    out.sort(function(a, b) { return b.s - a.s || a.i - b.i })
    return out.map(function(o) { return o.row })
  }

  // A held key repeats as release-then-press with nothing between. Qt marks
  // those, but on a busy machine it can miss the pair and a held Space would
  // tick on down the strap, so a press on the heels of its own release is
  // taken for a repeat too. No finger is that fast.
  property int upKey: 0
  property double upAt: 0
  function released(e) { if (!e.isAutoRepeat) { upKey = e.key; upAt = Date.now() } }
  function held(e) { return e.isAutoRepeat || (e.key === upKey && Date.now() - upAt < 12) }

  function handle(e) {
    if (!win.service || (e.modifiers & (Qt.AltModifier | Qt.MetaModifier))) return
    // With the agent in your hand, Esc puts it back and nothing else acts.
    if (win.dragging) { if (e.key === Qt.Key_Escape) win.dragStop(); e.accepted = true; return }
    var ctrl = !!(e.modifiers & Qt.ControlModifier), shift = !!(e.modifiers & Qt.ShiftModifier)
    if (win.findOpen) {
      var f = win.finder
      if (e.key === Qt.Key_Escape) win.findOpen = false
      else if (e.key === Qt.Key_F1) { win.findOpen = false; win.helpOpen = true }
      else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (!held(e)) { if (ctrl) f.open(); else f.go() } }
      else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !shift)) f.step(1)
      else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) f.step(-1)
      else if (e.key === Qt.Key_PageDown) f.scroll(0.8)
      else if (e.key === Qt.Key_PageUp) f.scroll(-0.8)
      else if (e.key === Qt.Key_Backspace) f.type(ctrl ? "" : f.query.slice(0, -1))
      else if (!ctrl && e.text && e.text.length === 1 && e.text >= " " && e.text !== "\x7f") f.type(f.query + e.text)
      // As on the F1 page: nothing reaches the cards underneath.
      e.accepted = true
      return
    }
    // F1 and start typing: every letter goes into the filter, so the page
    // needs no key of its own to start searching.
    if (win.helpOpen) {
      var found = matches(win.helpQuery)
      if (e.key === Qt.Key_F1) win.helpOpen = false
      else if (e.key === Qt.Key_Escape) { if (win.helpQuery) win.helpQuery = ""; else win.helpOpen = false }
      else if (e.key === Qt.Key_Backspace) { win.helpQuery = ctrl ? "" : win.helpQuery.slice(0, -1); win.helpPick = 0 }
      else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !shift)) { if (win.helpQuery) win.helpPick = Math.min(win.helpPick + 1, found.length - 1); else win.scrollHelp(0.2) }
      else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) { if (win.helpQuery) win.helpPick = Math.max(win.helpPick - 1, 0); else win.scrollHelp(-0.2) }
      else if (e.key === Qt.Key_PageDown) win.scrollHelp(0.8)
      else if (e.key === Qt.Key_PageUp) win.scrollHelp(-0.8)
      else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
        // Enter does what the picked row says, as if its key were pressed.
        var r = win.helpQuery ? found[win.helpPick] : null
        if (r && r.run) { win.helpOpen = false; r.run({ key: r.keys[0], modifiers: 0, isAutoRepeat: false }) }
      }
      else if (!ctrl && e.text && e.text.length === 1 && e.text >= " " && e.text !== "\x7f") { win.helpQuery += e.text; win.helpPick = 0 }
      // Anything else would act on a card the page is covering.
      e.accepted = true
      return
    }
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (r.keys.indexOf(e.key) < 0 || !!r.ctrl !== ctrl) continue
      if (r.shift !== undefined && r.shift !== shift) continue
      // A held Space must not tick its way down the whole strap.
      if (r.repeat || !held(e)) r.run(e)
      e.accepted = true
      return
    }
  }
}
