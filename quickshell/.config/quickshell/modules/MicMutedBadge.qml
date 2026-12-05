import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

// The bar's muted-mic glyph, again, for when the bar cannot be seen: a
// fullscreen window covers the top layer the bar lives on, and a game is
// exactly where an unnoticed mute (or an unnoticed live mic) costs something.
//
// Only on a screen whose workspace has a fullscreen window. Everywhere else the
// bar is showing the same glyph already, and a second copy in the corner would
// just be clutter over whatever is being worked on.
//
// On the overlay layer, which is the one layer Hyprland draws above fullscreen.
// Click-through and focusless like the volume OSD: it sits on top of a game for
// as long as the mic stays muted, so it must never take a click or a key.
Variants {
	model: Quickshell.screens

	// Quickshell only re-reads `hasFullscreen` when it refreshes the workspace
	// list, which a fullscreen toggle does not trigger by itself; without this
	// the badge never appeared until something else happened to refresh.
	property Connections fullscreenWatch: Connections {
		target: Hyprland

		function onRawEvent(event: HyprlandEvent): void {
			if (event.name === "fullscreen")
				Hyprland.refreshWorkspaces();
		}
	}

	PanelWindow {
		id: root

		required property var modelData

		readonly property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)

		screen: modelData
		visible: AudioState.allSourcesMuted && (monitor?.activeWorkspace?.hasFullscreen ?? false)

		WlrLayershell.layer: WlrLayer.Overlay
		WlrLayershell.namespace: "quickshell:mic-muted"
		WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

		anchors.bottom: true
		anchors.right: true
		margins.bottom: 8
		margins.right: 8
		exclusiveZone: 0
		color: "transparent"
		mask: Region {}

		implicitWidth: badge.implicitWidth
		implicitHeight: badge.implicitHeight

		Rectangle {
			id: badge

			implicitWidth: 32
			implicitHeight: 32
			radius: 8
			color: Theme.tooltipBg
			border.width: 1
			border.color: Theme.red

			BarText {
				anchors.centerIn: parent

				text: "󰍭"
				color: Theme.red
				font.pixelSize: Theme.fontIcon
			}
		}
	}
}
