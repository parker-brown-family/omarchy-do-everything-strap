import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes

// The "/" page: one search over every initiative, card, step and file, ticked
// ones too. The list is on the left; on the right the lit result is drawn
// where it lives, as layers: its initiative, its card, its step, its file.
//
// A dashed edge means a document: something outside the strap, not open yet.
Rectangle {
  id: root
  required property var win
  required property var keys
  property string query: ""
  // Held by id, so a list that reloads under the search keeps its light.
  property string pickId: ""

  readonly property var words: query.toLowerCase().split(/\s+/).filter(function(w) { return w })
  readonly property var rows: visible ? everything() : []
  readonly property var found: words.length ? matches() : []
  readonly property int at: {
    for (var i = 0; i < found.length; i++) if (found[i].id === pickId) return i
    return found.length ? 0 : -1
  }
  readonly property var hit: at >= 0 ? found[at] : null
  readonly property bool wide: sheet.width >= 760

  onVisibleChanged: { query = ""; pickId = "" }
  onHitChanged: { layers.contentY = 0; Qt.callLater(function() { if (root.at >= 0) list.positionViewAtIndex(root.at, ListView.Contain) }) }
  function type(q) { query = q; pickId = ""; list.positionViewAtBeginning() }
  function step(d) { if (found.length) pickId = found[Math.max(0, Math.min(at + d, found.length - 1))].id }
  function scroll(part) { layers.contentY = Math.max(0, Math.min(layers.contentY + part * layers.height, Math.max(0, layers.contentHeight - layers.height))) }

  // ---- what there is to find ----
  function short(p) { return (p || "").replace(/^\/home\/[^/]+/, "~") }
  function everything() {
    var out = [], files = {}, i, j
    function file(art, item, step, owner, k) {
      var where = art.path || art.url
      // One page on five cards is one result, found on the first of them.
      if (files[where]) { if (files[where].item !== item) files[where].also++; return }
      files[where] = { id: owner.id + "#" + k, kind: "file", item: item, step: step, art: art, also: 0, title: art.label,
        fields: [["FILE", short(where)], ["KIND", art.kind]], around: [item.title, step ? step.title : "", win.iniName(item)].join(" "), closed: win.shut(owner) }
      out.push(files[where])
    }
    for (i = 1; i < win.initiatives.length; i++)
      out.push({ id: win.initiatives[i].id, kind: "initiative", ini: win.initiatives[i], iniIndex: i, title: win.initiatives[i].name, fields: [["ABOUT", win.initiatives[i].about || ""]], around: "", closed: false })
    win.allItems.forEach(function(it) {
      out.push({ id: it.id, kind: "card", item: it, step: null, title: it.title, around: "", closed: win.shut(it),
        fields: [["WHY", it.why], ["DONE WHEN", it.done_when], ["WAITING ON IT", it.expects || ""], ["YOU SAID", it.asked || ""], ["WHY YOU", it.needs_them || ""], ["INITIATIVE", win.iniName(it)], ["PROJECT", short(it.project)], ["ADDED BY", it.by], ["CARD", it.id]] })
      it.steps.forEach(function(st) {
        out.push({ id: st.id, kind: "step", item: it, step: st, title: st.title, around: it.title + " " + win.iniName(it), closed: win.shut(st) || win.shut(it),
          fields: [["WHY", st.why], ["DONE WHEN", st.done_when], ["WAITING ON IT", st.expects || ""]] })
      })
      it.artifacts.forEach(function(a, k) { file(a, it, null, it, k) })
      it.steps.forEach(function(st) { st.artifacts.forEach(function(a, k) { file(a, it, st, st, k) }) })
    })
    return out
  }
  function count(kind) { return rows.filter(function(r) { return r.kind === kind }).length }

  // ---- matching: every word must be somewhere on the thing or around it, and
  // at least one on the thing itself. Skipped letters count in titles only,
  // and only close together; across a paragraph they would match anything. ----
  function loose(word, hay) {
    if (word.length < 3) return null
    for (var s = hay.indexOf(word[0]); s >= 0; s = hay.indexOf(word[0], s + 1)) {
      var at = [s], i = s + 1
      for (; i < hay.length && at.length < word.length && i - s < word.length * 2; i++) if (hay[i] === word[at.length]) at.push(i)
      if (at.length === word.length) return at
    }
    return null
  }
  function matches() {
    var rank = { initiative: 12, card: 8, step: 4, file: 0 }, out = []
    rows.forEach(function(r, n) {
      var title = r.title.toLowerCase(), around = r.around.toLowerCase(), total = 0, own = false, where = -1
      for (var k = 0; k < words.length; k++) {
        var w = words[k], s = 0
        if (title.indexOf(w) >= 0) { s = keys.score(w, title); own = true }
        else if (loose(w, title)) { s = 50; own = true }
        else {
          for (var f = 0; f < r.fields.length && !s; f++)
            if (String(r.fields[f][1]).toLowerCase().indexOf(w) >= 0) { s = 40 - 3 * f; own = true; if (where < 0) where = f }
          if (!s && around.indexOf(w) >= 0) s = 5
        }
        if (!s) return
        total += s
      }
      if (own) out.push({ row: r, s: total + rank[r.kind] - (r.closed ? 60 : 0), n: n, where: where })
    })
    out.sort(function(a, b) { return b.s - a.s || a.n - b.n })
    return out.map(function(o) { return Object.assign({ said: o.where >= 0 ? o.row.fields[o.where] : null }, o.row) })
  }

  // The same words with what was typed lit. Agents wrote this text, so it is
  // escaped first: the only markup that reaches the screen is ours.
  function safe(t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  function marked(text, title) {
    text = String(text || "").replace(/\s+/g, " ")
    var low = text.toLowerCase(), on = {}, out = "", i, k
    if (low.length !== text.length) return safe(text)
    words.forEach(function(w) {
      var p = low.indexOf(w), far = p < 0 && title ? loose(w, low) : null
      for (; p >= 0; p = low.indexOf(w, p + w.length)) for (k = 0; k < w.length; k++) on[p + k] = true
      if (far) far.forEach(function(q) { on[q] = true })
    })
    for (i = 0; i < text.length; i = k) {
      for (k = i + 1; k < text.length && !on[k] === !on[i]; k++);
      var part = safe(text.slice(i, k))
      out += on[i] ? "<font color=\"" + win.phosphor + "\"><b><u>" + part + "</u></b></font>" : part
    }
    return out
  }
  // A long line is cut to start a little before the first word found in it.
  function near(text) {
    text = String(text).replace(/\s+/g, " ")
    var low = text.toLowerCase(), first = -1
    words.forEach(function(w) { var p = low.indexOf(w); if (p >= 0 && (first < 0 || p < first)) first = p })
    if (first < 34) return marked(text)
    // A path has no spaces: its folders are its words.
    var cut = Math.max(text.lastIndexOf(" ", first - 14), text.lastIndexOf("/", first - 14))
    return "… " + marked(text.slice(cut + 1))
  }

  // ---- what Enter and Ctrl+Enter do ----
  function fileOf(h) {
    if (!h || h.kind === "initiative") return null
    if (h.kind === "file") return h.art
    var next = h.step
    for (var i = 0; !next && i < h.item.steps.length; i++) if (!win.shut(h.item.steps[i])) next = h.item.steps[i]
    return h.kind === "step" ? win.mainFile(h.step) || win.mainFile(h.item) : win.mainFile(h.item) || win.mainFile(next)
  }
  readonly property var doc: fileOf(hit)
  function open() {
    if (doc) { win.service.open(doc); win.say("Opening " + doc.label) }
    else if (hit) win.say(hit.kind === "initiative" ? "An initiative has no document. Enter goes to its cards" : "No document on this one. Enter goes to it")
  }
  function go() { if (hit) win.goTo(hit) }

  color: Qt.rgba(win.bg.r * 0.5, win.bg.g * 0.5, win.bg.b * 0.5, 0.82)
  MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: win.findOpen = false; onWheel: function(w) { w.accepted = !(w.modifiers & Qt.ControlModifier) } }

  Rectangle {
    id: sheet
    anchors.horizontalCenter: parent.horizontalCenter
    y: 16
    width: Math.min(parent.width - 32, 1080)
    // Fixed, so nothing moves under the eye while the list narrows.
    height: root.words.length ? parent.height - 32 : 150
    radius: 12
    color: win.paneFill
    border.width: 1; border.color: win.tint(win.hot, 0.6)
    RectangularShadow { z: -1; anchors.fill: parent; radius: 12; color: win.tint(win.phosphor, 0.22); blur: 34; spread: 2 }
    MouseArea { anchors.fill: parent }
    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 9; rightMargin: 9 } height: 3; color: win.phosphor }

    ColumnLayout {
      anchors { fill: parent; margins: 18; bottomMargin: 10 }
      spacing: 12
      RowLayout {
        Layout.fillWidth: true
        Words { Layout.fillWidth: true; text: "FIND ANYTHING"; font.pixelSize: 15; font.letterSpacing: 2.5; font.bold: true }
        Words { text: root.words.length ? (root.found.length ? root.at + 1 + " of " + root.found.length : "nothing") : ""; color: win.dim; font.pixelSize: 11 }
      }
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: 38
        radius: 8
        color: win.trayFill
        border.width: 1; border.color: win.phosphorFaint
        Row {
          anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
          spacing: 2
          Words { text: root.query || "Type a word, or a few"; color: root.query ? win.ink : win.dim; font.pixelSize: 15 }
          Rectangle { width: 2; height: 18; color: win.phosphor; anchors.verticalCenter: parent.verticalCenter
            SequentialAnimation on opacity { running: root.visible; loops: Animation.Infinite; NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } } }
        }
      }
      Words {
        visible: root.found.length === 0
        Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.dim; font.pixelSize: 12
        text: root.words.length ? "Nothing on the strap has that. It looks in titles, reasons, people and file names, not inside the documents."
          : "Looks through " + root.count("initiative") + " initiatives, " + root.count("card") + " cards, " + root.count("step") + " steps and " + root.count("file") + " files, ticked ones too."
      }

      GridLayout {
        visible: root.found.length > 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: root.wide ? 2 : 1
        columnSpacing: 8; rowSpacing: 8

        // ---- what was found, best first ----
        ListView {
          id: list
          Layout.fillWidth: true; Layout.fillHeight: true
          Layout.preferredWidth: 46; Layout.preferredHeight: 50
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          leftMargin: 12; rightMargin: 12; topMargin: 12; bottomMargin: 12
          spacing: 8
          model: root.found
          delegate: Layer {
            id: row
            required property var modelData
            required property int index
            width: list.width - 24
            lit: index === root.at
            z: lit ? 1 : 0
            document: modelData.kind === "file"
            spine: modelData.kind === "file" ? "transparent" : modelData.closed ? win.tint(win.ink, 0.2) : modelData.kind === "card" && modelData.item.status === "waiting" ? win.bad : win.hot
            opacity: lit ? 1 : modelData.closed ? 0.5 : 0.78
            tight: true
            Eyebrow {
              text: {
                var m = row.modelData
                if (m.kind === "initiative") return "Initiative"
                if (m.kind === "card") return (win.iniName(m.item) || "Card") + " · " + win.statusWord(m.item.status)
                if (m.kind === "step") return "Step · " + m.item.title
                return m.art.kind + " · " + (m.step ? m.step.title : m.item.title) + (m.also ? " + " + m.also + (m.also === 1 ? " card" : " cards") : "")
              }
            }
            Marked { text: root.marked(row.modelData.title, true); font.pixelSize: 13; font.bold: true; maximumLineCount: 2 }
            Marked { visible: !!row.modelData.said; text: row.modelData.said ? "<font color=\"" + win.hot + "\">" + root.safe(row.modelData.said[0]) + "</font>&nbsp; " + root.near(row.modelData.said[1]) : ""; font.pixelSize: 11; maximumLineCount: 1; opacity: 0.85 }
            MouseArea {
              parent: row; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
              onClicked: function(e) { root.pickId = row.modelData.id; if (e.modifiers & Qt.ControlModifier) root.open(); else root.go() }
            }
          }
        }

        // ---- where it lives: one layer inside the next ----
        Rectangle {
          Layout.fillWidth: true; Layout.fillHeight: true
          Layout.preferredWidth: 54; Layout.preferredHeight: 50
          radius: 10
          color: win.trayFill
          border.width: 1; border.color: win.line
          clip: true
          Flickable {
            id: layers
            anchors { fill: parent; margins: 1 }
            contentWidth: width
            contentHeight: stack.implicitHeight + 28
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
              id: stack
              readonly property var h: root.hit
              readonly property var it: h && h.item ? h.item : null
              readonly property var st: h && h.step ? h.step : null
              readonly property string kind: h ? h.kind : ""
              readonly property var ini: {
                for (var i = 1; h && i < win.initiatives.length; i++) if (win.initiatives[i].id === (h.ini ? h.ini.id : h.item.initiative)) return win.initiatives[i]
                return null
              }
              // The documents drawn: all of a card's or a step's own, or the one
              // Ctrl+Enter would open when it has none of its own.
              readonly property var docs: {
                if (!h || h.kind === "initiative") return []
                if (h.kind === "file") return [h.art]
                var own = (h.step || h.item).artifacts, other = root.fileOf(h)
                return own.length ? own : other ? [other] : []
              }
              readonly property var cards: h && h.kind === "initiative" ? win.allItems.filter(function(x) { return x.initiative === h.ini.id && !win.shut(x) }) : []
              readonly property var openSteps: h && h.kind === "card" ? h.item.steps.filter(function(s) { return !win.shut(s) }) : []
              x: 14; y: 14
              width: layers.width - 28
              spacing: 12

              // The outermost layer: what this is for.
              Rectangle {
                Layout.fillWidth: true
                implicitHeight: iniText.implicitHeight + 18
                radius: 8
                color: win.mix(win.trayFill, win.hot, stack.kind === "initiative" ? 0.3 : 0.15)
                border.width: stack.kind === "initiative" ? 2 : 1
                border.color: stack.kind === "initiative" ? win.phosphor : win.tint(win.hot, 0.35)
                Marked {
                  id: iniText
                  anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                  font.pixelSize: 12; maximumLineCount: 3
                  text: stack.ini ? "<b>" + root.marked(stack.ini.name.toUpperCase()) + "</b>&nbsp;&nbsp; " + root.marked(stack.ini.about || "") : "<b>NO INITIATIVE</b>"
                }
              }
              Words { visible: stack.kind === "initiative" && !stack.cards.length; text: "No open cards yet. Enter, then Shift+A asks an agent to add one."; color: win.dim; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap }
              Repeater {
                model: stack.cards.slice(0, 6)
                delegate: Layer {
                  required property var modelData
                  Layout.fillWidth: true
                  tight: true
                  spine: modelData.status === "waiting" ? win.bad : win.hot
                  Marked { text: root.safe(modelData.title); font.pixelSize: 13; font.bold: true; maximumLineCount: 2 }
                  Eyebrow { text: win.statusWord(modelData.status) + (win.dueWord(modelData) ? " · " + win.dueWord(modelData) : ""); color: win.dueSoon(modelData) ? win.bad : win.dim }
                }
              }
              Words { visible: stack.cards.length > 6; text: "and " + (stack.cards.length - 6) + " more"; color: win.dim; font.pixelSize: 11 }

              // The card, and inside it the step, and inside that the document.
              Layer {
                id: cardLayer
                visible: !!stack.it
                Layout.fillWidth: true
                lit: stack.kind === "card"
                spine: stack.it && stack.it.status === "waiting" ? win.bad : win.hot
                Eyebrow { text: stack.it ? "Card · " + win.statusWord(stack.it.status) : "" }
                Marked { text: stack.it ? root.marked(stack.it.title, stack.kind === "card") : ""; font.pixelSize: stack.kind === "card" ? 17 : 14; font.bold: true }
                // How it stands: loud when the day is near.
                Rectangle {
                  readonly property bool soon: !!stack.it && win.dueSoon(stack.it)
                  Layout.fillWidth: true
                  implicitHeight: stands.implicitHeight + 14
                  radius: 7
                  color: soon ? win.tint(win.bad, 0.24) : win.tint(win.hot, 0.1)
                  Words { id: stands; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
                    text: !stack.it ? "" : stack.it.status === "done" ? "Done" : stack.it.status === "dropped" ? "Not doing this" : win.whenLine(stack.it)
                    wrapMode: Text.Wrap; font.pixelSize: 12 }
                }
                Said { visible: stack.kind === "card"; label: "WHY"; body: stack.it ? stack.it.why : "" }
                Said { visible: stack.kind === "card"; label: "DONE WHEN"; body: stack.it ? stack.it.done_when : "" }
                ColumnLayout {
                  visible: stack.kind === "card" && !!stack.it && stack.it.steps.length > 0
                  Layout.fillWidth: true
                  spacing: 6
                  Eyebrow { text: stack.it ? (stack.it.steps.length - stack.openSteps.length) + " of " + stack.it.steps.length + " steps done" : "" }
                  Repeater {
                    model: stack.openSteps.slice(0, 3)
                    delegate: Layer { required property var modelData; Layout.fillWidth: true; tight: true; spine: win.tint(win.hot, 0.45); Marked { text: root.safe(modelData.title); font.pixelSize: 12; maximumLineCount: 1 } }
                  }
                  Words { visible: stack.openSteps.length > 3; text: "and " + (stack.openSteps.length - 3) + " more to do"; color: win.dim; font.pixelSize: 11 }
                }
                Layer {
                  visible: !!stack.st
                  Layout.fillWidth: true
                  lit: stack.kind === "step"
                  fill: win.mix(win.paneFill, win.ink, 0.05)
                  Eyebrow { text: stack.st ? "Step · " + win.statusWord(stack.st.status) : "" }
                  Marked { text: stack.st ? root.marked(stack.st.title, stack.kind === "step") : ""; font.pixelSize: stack.kind === "step" ? 16 : 13; font.bold: true }
                  Said { visible: stack.kind === "step"; label: "WHY"; body: stack.st ? stack.st.why : "" }
                  Said { visible: stack.kind === "step"; label: "DONE WHEN"; body: stack.st ? stack.st.done_when : "" }
                  Docs { visible: !!stack.st && stack.docs.length > 0 }
                }
                Docs { visible: !stack.st && stack.docs.length > 0 }
              }
            }
          }
        }
      }

      Words {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: win.said || (root.hit ? "↑ ↓  choose   ·   Enter  go to it" + (root.doc ? "   ·   Ctrl+Enter  open " + root.doc.label : "") + "   ·   Esc  close" : "Esc  close")
        color: win.said ? win.hot : win.dim; font.pixelSize: 11
      }
    }
  }

  component Words: Text { textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 12 }
  component Marked: Text { Layout.fillWidth: true; textFormat: Text.StyledText; color: win.ink; font.family: win.family; wrapMode: Text.Wrap; elide: Text.ElideRight }
  component Eyebrow: Text { Layout.fillWidth: true; textFormat: Text.PlainText; color: win.dim; font.family: win.family; font.pixelSize: 10; font.letterSpacing: 1.2; font.capitalization: Font.AllUppercase; elide: Text.ElideRight }
  component Said: ColumnLayout {
    property string label
    property string body
    Layout.fillWidth: true
    spacing: 2
    Words { text: label; color: win.hot; font.pixelSize: 9; font.letterSpacing: 1.4; font.bold: true }
    Marked { text: root.marked(body); font.pixelSize: 13; lineHeight: 1.2 }
  }

  // A sheet with a coloured spine, laid on whatever holds it.
  component Layer: Rectangle {
    id: layer
    property bool lit: false
    property bool tight: false
    property bool document: false
    property color spine: win.hot
    property color fill: document ? win.mix(win.paneFill, win.hot, 0.07) : win.paneFill
    default property alias content: col.data
    implicitHeight: col.implicitHeight + (tight ? 18 : 26)
    radius: 10
    color: lit ? win.mix(fill, win.hot, 0.16) : fill
    border.width: document ? 0 : lit ? 2 : 1
    border.color: lit ? win.phosphor : win.tint(win.hot, 0.25)
    RectangularShadow { visible: layer.lit; z: -1; anchors.fill: parent; radius: 10; color: win.tint(win.phosphor, 0.6); blur: 14; spread: 1 }
    RectangularShadow { visible: !layer.lit; z: -1; anchors.fill: parent; radius: 10; color: Qt.rgba(0, 0, 0, 0.35); blur: 8; offset.y: 2 }
    Item { visible: !layer.document; width: 4; height: parent.height; clip: true
      Rectangle { width: 24; height: parent.height; radius: 10; color: layer.lit ? win.phosphor : layer.spine } }
    Shape {
      visible: layer.document
      anchors { fill: parent; margins: 1 }
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: layer.lit ? win.phosphor : win.tint(win.hot, 0.6); strokeWidth: layer.lit ? 2 : 1
        strokeStyle: ShapePath.DashLine; dashPattern: layer.lit ? [3, 2] : [4, 3]; fillColor: "transparent"
        PathRectangle { width: layer.width - 2; height: layer.height - 2; radius: 10 }
      }
    }
    ColumnLayout {
      id: col
      anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 12; topMargin: layer.tight ? 9 : 13 }
      spacing: layer.tight ? 4 : 9
    }
  }

  component Docs: ColumnLayout {
    Layout.fillWidth: true
    spacing: 8
    Repeater {
      model: stack.docs.slice(0, 3)
      delegate: Layer {
        id: paper
        required property var modelData
        readonly property bool opens: !!root.doc && (modelData.path || modelData.url) === (root.doc.path || root.doc.url)
        Layout.fillWidth: true
        document: true
        tight: true
        lit: stack.kind === "file"
        Marked { text: root.marked(paper.modelData.label, stack.kind === "file"); font.pixelSize: stack.kind === "file" ? 15 : 12; font.bold: true; maximumLineCount: 2 }
        Words { Layout.fillWidth: true; text: root.short(paper.modelData.path || paper.modelData.url); color: win.dim; font.pixelSize: 10; elide: Text.ElideMiddle }
        Words { visible: paper.opens; text: "Ctrl+Enter opens it"; color: win.hot; font.pixelSize: 10 }
      }
    }
    Words { visible: stack.docs.length > 3; text: "and " + (stack.docs.length - 3) + " more"; color: win.dim; font.pixelSize: 11 }
  }
}
