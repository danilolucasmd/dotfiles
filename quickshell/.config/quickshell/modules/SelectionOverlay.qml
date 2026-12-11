import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// The screen the area picker draws over: one surface per monitor, so a window
// on either can be hovered and a region dragged on either. See
// SelectionState.qml for what is being picked and select-area.sh for who asks.
//
// It keeps slurp's look, because that was measured and liked: a 25% white wash
// over everything but the selection, which comes out in its untouched colours,
// so the hover feedback is the window lifting out of the wash. The border and
// the size label are the additions, there to show a keyboard selection that no
// pointer is pointing at.
Variants {
	model: Quickshell.screens

	PanelWindow {
		id: win

		required property var modelData
		readonly property bool focusedScreen: Hyprland.focusedMonitor?.name === modelData.name
		// The selection in this surface's own coordinates.
		readonly property rect local: Qt.rect(SelectionState.sel.x - modelData.x, SelectionState.sel.y - modelData.y, SelectionState.sel.width, SelectionState.sel.height)
		readonly property bool hasSel: SelectionState.kind !== ""

		screen: modelData
		visible: SelectionState.active

		WlrLayershell.layer: WlrLayer.Overlay
		// Its own namespace so the no-animation layer rule in hyprland.lua can
		// find it: a fade-out would still be on screen for grim to capture.
		WlrLayershell.namespace: "quickshell:selection"
		// Exclusive on one surface only, the focused monitor's; the compositor
		// can only hand the keyboard to one of them anyway.
		WlrLayershell.keyboardFocus: focusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
		// Over the bar too: it is part of what a screenshot can take.
		exclusionMode: ExclusionMode.Ignore

		anchors.top: true
		anchors.bottom: true
		anchors.left: true
		anchors.right: true
		color: "transparent"

		onVisibleChanged: {
			if (visible)
				keys.forceActiveFocus();
		}

		// The wash, as four bands around the selection rather than one rect
		// under it: anything drawn over the selection would tint it.
		Item {
			anchors.fill: parent

			readonly property real sx: win.hasSel ? Math.max(0, Math.min(width, win.local.x)) : width
			readonly property real sy: win.hasSel ? Math.max(0, Math.min(height, win.local.y)) : height
			readonly property real ex: win.hasSel ? Math.max(sx, Math.min(width, win.local.x + win.local.width)) : width
			readonly property real ey: win.hasSel ? Math.max(sy, Math.min(height, win.local.y + win.local.height)) : height

			Rectangle {
				color: "#40ffffff"
				x: 0
				y: 0
				width: parent.width
				height: parent.sy
			}
			Rectangle {
				color: "#40ffffff"
				x: 0
				y: parent.ey
				width: parent.width
				height: parent.height - parent.ey
			}
			Rectangle {
				color: "#40ffffff"
				x: 0
				y: parent.sy
				width: parent.sx
				height: parent.ey - parent.sy
			}
			Rectangle {
				color: "#40ffffff"
				x: parent.ex
				y: parent.sy
				width: parent.width - parent.ex
				height: parent.ey - parent.sy
			}
		}

		Rectangle {
			visible: win.hasSel
			x: win.local.x - border.width
			y: win.local.y - border.width
			width: win.local.width + border.width * 2
			height: win.local.height + border.width * 2
			color: "transparent"
			border.width: 2
			border.color: Theme.blue
		}

		// What slurp's -d drew: the size, just above the selection, or inside
		// its top edge when the selection starts at the top of the screen.
		Rectangle {
			visible: win.hasSel && win.local.width > 0
			x: Math.max(0, Math.min(win.width - width, win.local.x))
			y: win.local.y - height - 6 >= 0 ? win.local.y - height - 6 : Math.max(0, win.local.y) + 6
			width: sizeLabel.implicitWidth + 12
			height: sizeLabel.implicitHeight + 6
			radius: 4
			color: Theme.tooltipBg

			Text {
				id: sizeLabel

				anchors.centerIn: parent
				text: `${Math.round(SelectionState.sel.width)}×${Math.round(SelectionState.sel.height)}`
				color: Theme.fg
				font.family: Theme.fontFamily
				font.pixelSize: Theme.fontText
			}
		}

		// The keys, because nothing else on screen says the keyboard works.
		Rectangle {
			visible: win.focusedScreen
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.bottom: parent.bottom
			anchors.bottomMargin: 24
			width: hint.implicitWidth + 24
			height: hint.implicitHeight + 12
			radius: 6
			color: Theme.tooltipBg
			border.width: 1
			border.color: Theme.tooltipBorder

			Text {
				id: hint

				anchors.centerIn: parent
				text: "hjkl window · f screen · enter take · esc cancel"
				color: Theme.dim
				font.family: Theme.fontFamily
				font.pixelSize: Theme.fontText
			}
		}

		MouseArea {
			id: mouse

			property real pressX: 0
			property real pressY: 0
			property bool dragging: false

			anchors.fill: parent
			hoverEnabled: true
			cursorShape: Qt.CrossCursor

			onPressed: event => {
				pressX = event.x + win.modelData.x;
				pressY = event.y + win.modelData.y;
				dragging = false;
			}

			onPositionChanged: event => {
				const gx = event.x + win.modelData.x;
				const gy = event.y + win.modelData.y;
				if (pressed) {
					if (!dragging && Math.abs(gx - pressX) + Math.abs(gy - pressY) > 4)
						dragging = true;
					if (dragging)
						SelectionState.pickRegion(pressX, pressY, gx, gy);
					return;
				}
				const i = SelectionState.windowAt(gx, gy);
				if (i >= 0)
					SelectionState.pickWindow(i);
			}

			onReleased: event => {
				if (dragging) {
					dragging = false;
					SelectionState.confirm();
					return;
				}
				const i = SelectionState.windowAt(event.x + win.modelData.x, event.y + win.modelData.y);
				if (i >= 0) {
					SelectionState.pickWindow(i);
					SelectionState.confirm();
				}
			}
		}

		// Bare keys on purpose. None of them is a Hyprland bind, so they reach
		// this surface untouched; with super held, the compositor's own binds
		// (focus, maximise) would take them first.
		Item {
			id: keys

			focus: true
			Keys.onPressed: event => {
				switch (event.key) {
				case Qt.Key_H:
				case Qt.Key_Left:
					SelectionState.move("h");
					break;
				case Qt.Key_J:
				case Qt.Key_Down:
					SelectionState.move("j");
					break;
				case Qt.Key_K:
				case Qt.Key_Up:
					SelectionState.move("k");
					break;
				case Qt.Key_L:
				case Qt.Key_Right:
					SelectionState.move("l");
					break;
				case Qt.Key_F:
					SelectionState.toggleOutput();
					break;
				case Qt.Key_Return:
				case Qt.Key_Enter:
					SelectionState.confirm();
					break;
				case Qt.Key_Escape:
					SelectionState.cancel();
					break;
				default:
					return;
				}
				event.accepted = true;
			}
		}
	}
}
