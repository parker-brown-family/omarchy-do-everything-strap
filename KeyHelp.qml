import QtQuick
import QtQuick.Layouts

// The F1 page: every row of StrapKeys that has something to say, by heading.
Rectangle {
  id: root
  required property var win
  required property var rows
  // Rows matching what was typed, best first; empty when nothing is typed.
  property var found: []
  readonly property var groups: ["Move", "Do", "Window"]
  function rowsOf(g) { return rows.filter(function(r) { return r.group === g }) }
  function scroll(part) {
    var max = Math.max(0, page.contentHeight - page.height)
    page.contentY = Math.max(0, Math.min(page.contentY + part * page.height, max))
  }
  onVisibleChanged: if (visible) page.contentY = 0

  color: Qt.rgba(win.bg.r * 0.5, win.bg.g * 0.5, win.bg.b * 0.5, 0.82)
  MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: win.helpOpen = false; onWheel: function(w) { w.accepted = !(w.modifiers & Qt.ControlModifier) } }

  Rectangle {
    id: sheet
    // The top edge stays put while the filter narrows the list under it.
    anchors.horizontalCenter: parent.horizontalCenter
    y: 16
    width: Math.min(parent.width - 32, 940)
    height: Math.min(parent.height - 32, body.implicitHeight + 40)
    radius: 10
    color: win.paneFill
    border.width: 1; border.color: win.tint(win.hot, 0.6)
    MouseArea { anchors.fill: parent }

    Flickable {
      id: page
      anchors { fill: parent; margins: 20 }
      contentWidth: width
      contentHeight: body.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      ColumnLayout {
        id: body
        width: page.width
        spacing: 14
        RowLayout {
          Layout.fillWidth: true
          Text { Layout.fillWidth: true; text: "KEYS"; color: win.ink; font.family: win.family; font.pixelSize: 15; font.letterSpacing: 2.5; font.bold: true }
          Text { text: (page.contentHeight > page.height + 1 ? "↓  more below   ·   " : "") + (win.helpQuery ? "Enter does it  ·  Esc clears" : "F1 or Esc closes"); color: win.dim; font.family: win.family; font.pixelSize: 11 }
        }
        // The filter. It needs no click and no key: typing on this page fills it.
        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 34
          radius: 6
          color: win.trayFill
          border.width: 1; border.color: win.helpQuery ? win.hot : win.tint(win.ink, 0.12)
          Row {
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text { text: win.helpQuery || "Type to filter: a key, or what you want to do"; textFormat: Text.PlainText; color: win.helpQuery ? win.ink : win.dim; font.family: win.family; font.pixelSize: 13 }
            Rectangle { width: 2; height: 16; color: win.hot; anchors.verticalCenter: parent.verticalCenter
              SequentialAnimation on opacity { running: root.visible; loops: Animation.Infinite; NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } } }
          }
          Text { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            visible: !!win.helpQuery; text: root.found.length + (root.found.length === 1 ? " match" : " matches"); color: win.dim; font.family: win.family; font.pixelSize: 11 }
        }
        // What matches, best first. The lit row is the one Enter runs.
        Text { visible: !!win.helpQuery && root.found.length === 0; text: "Nothing matches. Backspace, or Esc to clear."; color: win.dim; font.family: win.family; font.pixelSize: 12 }
        ColumnLayout {
          visible: !!win.helpQuery
          Layout.fillWidth: true
          spacing: 4
          Repeater {
            model: root.found
            delegate: Rectangle {
              id: hit
              required property var modelData
              required property int index
              readonly property bool lit: index === win.helpPick
              Layout.fillWidth: true
              implicitHeight: hitRow.implicitHeight + 12
              radius: 6
              color: lit ? win.tint(win.hot, 0.16) : "transparent"
              border.width: lit ? 1 : 0; border.color: win.hot
              MouseArea { anchors.fill: parent; onClicked: { win.helpPick = hit.index } onDoubleClicked: { if (hit.modelData.run) { win.helpOpen = false; hit.modelData.run({ key: hit.modelData.keys[0], modifiers: 0, isAutoRepeat: false }) } } }
              RowLayout {
                id: hitRow
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                spacing: 12
                Row {
                  Layout.preferredWidth: 112
                  spacing: 4
                  Repeater {
                    model: hit.modelData.show
                    delegate: Rectangle {
                      required property string modelData
                      readonly property bool cap: modelData !== "–"
                      width: Math.max(cap ? 24 : 8, hitCap.implicitWidth + (cap ? 12 : 0)); height: 22
                      radius: 4
                      color: cap ? win.cardFill : "transparent"
                      border.width: cap ? 1 : 0; border.color: win.tint(win.ink, 0.3)
                      Text { id: hitCap; anchors.centerIn: parent; text: parent.modelData; color: win.ink; font.family: win.family; font.pixelSize: 11; font.bold: true }
                    }
                  }
                }
                Text { Layout.fillWidth: true; text: hit.modelData.says; textFormat: Text.PlainText; color: win.ink; font.family: win.family; font.pixelSize: 12; wrapMode: Text.Wrap }
                Text { text: hit.modelData.group.toUpperCase(); color: win.dim; font.family: win.family; font.pixelSize: 9; font.letterSpacing: 1.2 }
              }
            }
          }
        }
        GridLayout {
          id: cols
          visible: !win.helpQuery
          Layout.fillWidth: true
          columns: page.width >= 720 ? 2 : 1
          columnSpacing: 32
          rowSpacing: 18
          Repeater {
            model: root.groups
            delegate: ColumnLayout {
              id: groupCol
              required property string modelData
              required property int index
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              Layout.alignment: Qt.AlignTop
              // Two columns: moving on the left, doing and the window on the right.
              Layout.rowSpan: cols.columns === 2 && index === 0 ? 2 : 1
              spacing: 7
              Text { text: groupCol.modelData.toUpperCase(); color: win.hot; font.family: win.family; font.pixelSize: 10; font.letterSpacing: 1.4; font.bold: true }
              Repeater {
                model: root.rowsOf(groupCol.modelData)
                delegate: RowLayout {
                  id: keyRow
                  required property var modelData
                  Layout.fillWidth: true
                  spacing: 12
                  Row {
                    Layout.preferredWidth: 112
                    Layout.alignment: Qt.AlignTop
                    spacing: 4
                    Repeater {
                      model: keyRow.modelData.show
                      delegate: Rectangle {
                        required property string modelData
                        readonly property bool cap: modelData !== "–"
                        width: Math.max(cap ? 24 : 8, capText.implicitWidth + (cap ? 12 : 0)); height: 22
                        radius: 4
                        color: cap ? win.cardFill : "transparent"
                        border.width: cap ? 1 : 0; border.color: win.tint(win.ink, 0.3)
                        Text { id: capText; anchors.centerIn: parent; text: parent.modelData; color: win.ink; font.family: win.family; font.pixelSize: 11; font.bold: true }
                      }
                    }
                  }
                  Text { Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; text: keyRow.modelData.says; color: win.ink; font.family: win.family; font.pixelSize: 12; wrapMode: Text.Wrap; topPadding: 3 }
                }
              }
            }
          }
        }
      }
    }
  }
}
