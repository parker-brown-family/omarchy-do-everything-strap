import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// The strap folded into the bar: a clipboard with a tick and the number of
// open items. Click shows or hides the strap window.
Panel {
  id: root
  manageIpc: false

  property var service: null
  function resolveService() {
    var shell = bar ? bar.shell : null
    var found = shell && typeof shell.serviceFor === "function" ? shell.serviceFor(moduleName) : null
    if (found !== service) service = found
  }
  onBarChanged: resolveService()
  onModuleNameChanged: resolveService()
  Component.onCompleted: resolveService()
  Timer { interval: 1000; repeat: true; running: !root.service; onTriggered: root.resolveService() }

  readonly property string icon: "\u{F0C8B}"  // nf-md-clipboard_check_outline
  readonly property int count: service ? service.openCount : 0
  readonly property bool vertical: bar ? bar.vertical : false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.vertical || root.count === 0 ? root.icon : root.icon + " " + root.count
    active: root.service ? root.service.waitingCount > 0 : false
    horizontalMargin: 8.75
    verticalPadding: 8.75
    tooltipText: root.service && root.service.shown ? "" : "Do Everything Strap"
    onPressed: function(b) { if (root.service) root.service.toggle() }
  }
}
