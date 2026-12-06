import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PomodoroModel.js" as Model

PanelWindow {
  id: root

  // State bindings from BarWidget
  property bool open: false
  property string phase: "idle" // "idle", "work", "break"
  property bool running: false
  property bool paused: false
  property int remainingSeconds: 0
  property int totalSeconds: 0
  property int workMinutes: 25
  property int breakMinutes: 5
  property int cycleCount: 0
  property string formattedTime: "00:00"
  property color currentPhaseColor: Commons.Color.accent
  property bool hasKeyboardFocus: true

  // Zen Mode & Hover State
  property bool bottomHovered: false
  property bool topHovered: false
  property bool mouseRecentlyMoved: false

  // In Zen mode (running): controls are 100% hidden unless explicitly hovering
  // When idle or paused: controls are visible so you can start/resume
  readonly property bool showBottomControls: !root.running || bottomHovered || mouseRecentlyMoved
  readonly property bool showTopControls: !root.running || topHovered || mouseRecentlyMoved

  Timer {
    id: mouseInactivityTimer
    interval: 1800
    repeat: false
    onTriggered: {
      root.mouseRecentlyMoved = false
    }
  }

  function handleMouseMove(mouseX, mouseY) {
    if (!root.running) return

    // Hover detection for bottom controls zone and top bar zone
    root.bottomHovered = (mouseY > (root.height - Style.space(140)))
    root.topHovered = (mouseY < Style.space(70))

    root.mouseRecentlyMoved = true
    mouseInactivityTimer.restart()
  }

  // Entering running state immediately engages Zen mode (hides all menus)
  onRunningChanged: {
    if (root.running) {
      root.bottomHovered = false
      root.topHovered = false
      root.mouseRecentlyMoved = false
      mouseInactivityTimer.stop()
    }
  }

  onOpenChanged: {
    if (root.open) {
      if (root.running) {
        root.bottomHovered = false
        root.topHovered = false
        root.mouseRecentlyMoved = false
        mouseInactivityTimer.stop()
      }
      Qt.callLater(function() {
        if (!root.open) return
        keyCatcher.forceActiveFocus()
      })
    }
  }

  // Action Signals
  signal closeRequested()
  signal togglePauseRequested()
  signal skipRequested()
  signal resetRequested()
  signal startTimerRequested(var workMin, var breakMin)

  // Derived Properties
  readonly property real progressFraction: {
    if (root.totalSeconds <= 0) return 0.0
    var fraction = 1.0 - (root.remainingSeconds / root.totalSeconds)
    return Math.max(0.0, Math.min(1.0, fraction))
  }

  readonly property int progressPercent: Math.round(progressFraction * 100)

  readonly property string phaseTitle: {
    if (root.phase === "work") return "FOCUS SESSION"
    if (root.phase === "break") return "SHORT BREAK"
    if (root.paused) return "SESSION PAUSED"
    return "READY TO FOCUS"
  }

  readonly property string phaseIcon: {
    if (root.paused) return "󰏤"
    if (root.phase === "break") return "󰤆"
    return "󰄉"
  }

  readonly property string substatus: {
    if (root.phase === "work") return root.workMinutes + " min focus period • Cycle #" + root.cycleCount
    if (root.phase === "break") return root.breakMinutes + " min recharge break • Stretch and rest your eyes"
    if (root.paused) return "Timer paused • Press Space to resume"
    return "Pomodoro Timer • Select a preset or press Start"
  }

  // Layer-shell setup
  visible: root.open
  anchors { top: true; bottom: true; left: true; right: true }
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "omarchy-pomodoro-fullscreen"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: (root.open && root.hasKeyboardFocus)
    ? WlrKeyboardFocus.Exclusive
    : WlrKeyboardFocus.None

  // Screensaver Burn-in Protection Drift
  Item {
    id: driftItem
    property real driftX: 0
    property real driftY: 0

    SequentialAnimation on driftX {
      running: root.open
      loops: Animation.Infinite
      NumberAnimation { from: -14; to: 14; duration: 28000; easing.type: Easing.InOutSine }
      NumberAnimation { from: 14; to: -14; duration: 28000; easing.type: Easing.InOutSine }
    }

    SequentialAnimation on driftY {
      running: root.open
      loops: Animation.Infinite
      NumberAnimation { from: -10; to: 10; duration: 22000; easing.type: Easing.InOutSine }
      NumberAnimation { from: 10; to: -10; duration: 22000; easing.type: Easing.InOutSine }
    }
  }

  // 1. Deep Atmospheric Scrim & Ambient Glow
  Rectangle {
    id: backdrop
    anchors.fill: parent
    color: Qt.rgba(0.04, 0.05, 0.08, 0.95)

    // Soft Ambient Glow behind the timer
    Rectangle {
      id: ambientGlow
      width: Math.min(parent.width, parent.height) * 0.70
      height: width
      radius: width / 2
      anchors.centerIn: parent
      anchors.horizontalCenterOffset: driftItem.driftX
      anchors.verticalCenterOffset: driftItem.driftY

      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop {
          position: 0.0
          color: Qt.rgba(root.currentPhaseColor.r, root.currentPhaseColor.g, root.currentPhaseColor.b, 0.16)
        }
        GradientStop {
          position: 0.5
          color: Qt.rgba(root.currentPhaseColor.r, root.currentPhaseColor.g, root.currentPhaseColor.b, 0.04)
        }
        GradientStop {
          position: 1.0
          color: "transparent"
        }
      }

      // Gentle breathing animation
      SequentialAnimation on opacity {
        running: root.open && root.running
        loops: Animation.Infinite
        NumberAnimation { from: 0.65; to: 1.0; duration: 3200; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.65; duration: 3200; easing.type: Easing.InOutSine }
      }
    }

    // Backdrop mouse area: tracks movement for Zen hover reveal, double-clicks to exit
    MouseArea {
      id: fullScreenMouseArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: (root.running && !root.showBottomControls && !root.showTopControls) ? Qt.BlankCursor : Qt.ArrowCursor
      onPositionChanged: function(mouse) {
        root.handleMouseMove(mouse.x, mouse.y)
      }
      onDoubleClicked: root.closeRequested()
    }
  }

  // 2. Keyboard Event Catcher
  Item {
    id: keyCatcher
    anchors.fill: parent
    focus: true

    Keys.onEscapePressed: function(event) {
      root.closeRequested()
      event.accepted = true
    }

    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Space) {
        root.togglePauseRequested()
        event.accepted = true
      } else if (event.key === Qt.Key_S) {
        root.skipRequested()
        event.accepted = true
      } else if (event.key === Qt.Key_R) {
        root.resetRequested()
        event.accepted = true
      } else if (event.key === Qt.Key_F || event.key === Qt.Key_F11 || event.key === Qt.Key_Q) {
        root.closeRequested()
        event.accepted = true
      } else if (event.key === Qt.Key_1) {
        root.startTimerRequested(25, 5)
        event.accepted = true
      } else if (event.key === Qt.Key_2) {
        root.startTimerRequested(50, 10)
        event.accepted = true
      } else if (event.key === Qt.Key_3) {
        root.startTimerRequested(45, 15)
        event.accepted = true
      } else if (event.key === Qt.Key_4) {
        root.startTimerRequested(20, 5)
        event.accepted = true
      }
    }

    // 3. Top Header Bar (Subtle branding + Exit button, hidden in Zen mode, visible on hover)
    Item {
      id: topHeaderBar
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: Style.space(64)
      opacity: root.showTopControls ? 1.0 : 0.0
      visible: opacity > 0

      Behavior on opacity {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
      }

      HoverHandler {
        onHoveredChanged: {
          root.topHovered = hovered
          if (!hovered && root.running) {
            mouseInactivityTimer.restart()
          }
        }
      }

      // Left: Subtle Branding
      Row {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(32)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(10)
        opacity: 0.75

        Rectangle {
          width: Style.space(26)
          height: Style.space(26)
          radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(4)
          color: Qt.rgba(root.currentPhaseColor.r, root.currentPhaseColor.g, root.currentPhaseColor.b, 0.20)
          border.width: 1
          border.color: root.currentPhaseColor

          Text {
            anchors.centerIn: parent
            text: root.phaseIcon
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            color: root.currentPhaseColor
          }
        }

        Text {
          textFormat: Text.PlainText
          text: "Pomodoro Focus Display"
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
          color: Commons.Color.foreground
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      // Right: Quick Exit Button
      Row {
        anchors.right: parent.right
        anchors.rightMargin: Style.space(32)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(10)

        Button {
          bordered: true
          iconText: "󰹑"
          text: "Exit Fullscreen"
          tooltipText: "Exit fullscreen screensaver display (Esc)"
          onClicked: root.closeRequested()
        }
      }
    }

    // 4. Centerpiece Countdown Cluster (Zen Mode Core)
    Item {
      id: centerCluster
      anchors.centerIn: parent
      anchors.horizontalCenterOffset: driftItem.driftX
      anchors.verticalCenterOffset: driftItem.driftY - Style.space(16)
      width: Math.min(parent.width - Style.space(64), Style.space(640))
      height: contentColumn.implicitHeight

      Column {
        id: contentColumn
        anchors.centerIn: parent
        spacing: Style.space(16)
        width: parent.width

        // Minimal Phase Status Tag
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          height: Style.space(28)
          width: phaseRow.implicitWidth + Style.space(24)
          radius: height / 2
          color: Qt.rgba(root.currentPhaseColor.r, root.currentPhaseColor.g, root.currentPhaseColor.b, 0.14)
          border.width: 1
          border.color: Qt.rgba(root.currentPhaseColor.r, root.currentPhaseColor.g, root.currentPhaseColor.b, 0.40)

          Row {
            id: phaseRow
            anchors.centerIn: parent
            spacing: Style.space(8)

            Text {
              text: root.phaseIcon
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              color: root.currentPhaseColor
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              textFormat: Text.PlainText
              text: root.phaseTitle
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 2
              color: root.currentPhaseColor
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              visible: root.phase === "work" && root.cycleCount > 0
              textFormat: Text.PlainText
              text: "• CYCLE #" + root.cycleCount
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.5
              color: Qt.darker(Commons.Color.foreground, 1.3)
              anchors.verticalCenter: parent.verticalCenter
            }
          }
        }

        // Giant Digital Time Countdown (Hero Element)
        Item {
          anchors.horizontalCenter: parent.horizontalCenter
          width: parent.width
          height: timeDisplay.implicitHeight

          Text {
            id: timeDisplay
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.formattedTime
            font.family: Style.font.family
            font.pixelSize: Math.max(64, Math.min(root.width * 0.18, Style.space(120)))
            font.bold: true
            color: (root.phase === "break") ? root.currentPhaseColor : Commons.Color.foreground
            opacity: root.paused ? 0.6 : 1.0

            Behavior on opacity {
              NumberAnimation { duration: 250 }
            }

            // Pulsing opacity while paused
            SequentialAnimation on opacity {
              running: root.open && root.paused
              loops: Animation.Infinite
              NumberAnimation { from: 0.40; to: 0.85; duration: 1200; easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.85; to: 0.40; duration: 1200; easing.type: Easing.InOutSine }
            }
          }
        }

        // Sleek Minimalist Progress Bar
        Item {
          id: progressTrack
          width: Math.min(Style.space(420), parent.width * 0.80)
          height: Style.space(6)
          anchors.horizontalCenter: parent.horizontalCenter

          Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.12)
          }

          Rectangle {
            height: parent.height
            radius: height / 2
            color: root.currentPhaseColor
            width: Math.max(height, parent.width * root.progressFraction)

            Behavior on width {
              NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
            }
          }
        }

        // Progress Details & Human Remaining Time
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(14)
          opacity: 0.75

          Text {
            textFormat: Text.PlainText
            text: root.progressPercent + "% elapsed"
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            color: Qt.darker(Commons.Color.foreground, 1.4)
          }

          Text {
            text: "•"
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            color: Qt.darker(Commons.Color.foreground, 1.8)
          }

          Text {
            textFormat: Text.PlainText
            text: Model.formatRemainingHuman(root.remainingSeconds) + " remaining"
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            color: root.currentPhaseColor
          }
        }

        // Subtle Subtitle (Hidden in active Zen mode)
        Text {
          visible: !root.running || root.paused
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: root.substatus
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          color: Qt.darker(Commons.Color.foreground, 1.6)
        }
      }
    }

    // 5. Floating Playback & Control Bar (Hidden in Zen mode, fades in on hover)
    Rectangle {
      id: floatingControlBar
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(32)
      anchors.horizontalCenter: parent.horizontalCenter
      width: controlCol.implicitWidth + Style.space(28)
      height: controlCol.implicitHeight + Style.space(16)
      radius: Style.cornerRadius > 0 ? (Style.cornerRadius * 1.5) : Style.space(16)
      color: Qt.rgba(0.06, 0.07, 0.10, 0.92)
      border.width: 1
      border.color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.18)
      opacity: root.showBottomControls ? 1.0 : 0.0
      visible: opacity > 0

      Behavior on opacity {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
      }

      HoverHandler {
        onHoveredChanged: {
          root.bottomHovered = hovered
          if (!hovered && root.running) {
            mouseInactivityTimer.restart()
          }
        }
      }

      Column {
        id: controlCol
        anchors.centerIn: parent
        spacing: Style.space(8)

        // Actions Row (Streamlined for Zen mode when running)
        RowLayout {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(8)

          // Play / Pause / Resume
          Button {
            bordered: true
            active: root.running
            iconText: root.running ? "󰏤" : "󰐊"
            text: root.running ? "Pause" : (root.paused ? "Resume" : "Start")
            tooltipText: "Toggle pause / resume (Space)"
            onClicked: root.togglePauseRequested()
          }

          // Skip Phase (only when session active)
          Button {
            visible: root.running || root.paused
            bordered: true
            iconText: "󰒭"
            text: "Skip"
            tooltipText: "Skip to next phase (S)"
            onClicked: root.skipRequested()
          }

          // Reset Timer (only when session active)
          Button {
            visible: root.running || root.paused
            bordered: true
            iconText: "󰓛"
            text: "Reset"
            tooltipText: "Stop and reset timer (R)"
            onClicked: root.resetRequested()
          }

          // Presets (Only shown when idle to avoid cluttering running session)
          Button {
            visible: !root.running && !root.paused
            bordered: true
            text: "25+5"
            tooltipText: "Start Classic 25m focus + 5m break (1)"
            onClicked: root.startTimerRequested(25, 5)
          }

          Button {
            visible: !root.running && !root.paused
            bordered: true
            text: "50+10"
            tooltipText: "Start Deep Work 50m focus + 10m break (2)"
            onClicked: root.startTimerRequested(50, 10)
          }

          Button {
            visible: !root.running && !root.paused
            bordered: true
            text: "45+15"
            tooltipText: "Start Balanced 45m focus + 15m break (3)"
            onClicked: root.startTimerRequested(45, 15)
          }

          // Exit Fullscreen
          Button {
            bordered: true
            iconText: "󰅖"
            text: "Exit"
            tooltipText: "Exit Fullscreen (Esc)"
            onClicked: root.closeRequested()
          }
        }

        // Keyboard Shortcut Hints (Only shown when idle to keep running mode ultra-clean)
        Text {
          visible: !root.running
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: "[Space] Pause/Resume   •   [S] Skip   •   [R] Reset   •   [1-4] Presets   •   [Esc] Exit"
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.40)
        }
      }
    }
  }
}
