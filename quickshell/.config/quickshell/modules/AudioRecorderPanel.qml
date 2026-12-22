import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.components

// The audio recorder: super+U, Enter to start, super+U, Enter to stop and save.
//
// Enter acts and then closes the panel, both ways round. Starting is usually
// done on the way into a call, where a card left over the meeting window is in
// the way, and the bar's wave already says a recording is live; stopping ends
// in the "Recording saved" notification, which is where the file is.
//
// The graph is live while the panel is up even with nothing recording, so
// opening it doubles as a check that the microphone and the output are being
// heard before a take that depends on them.
Panel {
	id: root

	readonly property bool live: AudioRecorderState.running && !AudioRecorderState.stopping

	function act(): void {
		AudioRecorderState.toggleRecording();
		AudioRecorderState.close();
	}

	open: AudioRecorderState.panelOpen
	onDismissed: AudioRecorderState.close()
	onKeyPressed: event => {
		if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
			return;
		root.act();
		event.accepted = true;
	}

	RowLayout {
		Layout.fillWidth: true

		Text {
			Layout.fillWidth: true
			text: root.live ? "Recording audio" : "Audio recorder"
			color: root.live ? Theme.red : Theme.fg
			font.family: Theme.fontFamily
			font.pixelSize: Theme.fontText
			font.bold: true
		}

		Text {
			text: root.live ? AudioRecorderState.elapsedText : "0:00"
			color: root.live ? Theme.fg : Theme.dim
			font.family: Theme.fontFamily
			font.pixelSize: 15
			font.bold: true
		}
	}

	// One bar per 50ms sample across the card's width, mirrored about the
	// middle. Positioned by index rather than laid out in a Row, so the bars
	// spread to whatever width the card is instead of a fixed pitch.
	Item {
		id: graph

		Layout.fillWidth: true
		Layout.preferredHeight: 56

		readonly property real pitch: width / AudioRecorderState.historyLength

		Repeater {
			model: AudioRecorderState.historyLength

			Rectangle {
				required property int index

				x: index * graph.pitch
				anchors.verticalCenter: parent.verticalCenter
				width: Math.max(1, graph.pitch - 1)
				height: Math.max(1, graph.height * AudioRecorderState.history[index])
				color: root.live ? Theme.red : Theme.dim
			}
		}
	}

	Rectangle {
		Layout.fillWidth: true
		Layout.preferredHeight: 34
		radius: 6
		color: button.containsMouse ? Theme.tooltipBorder : Theme.bg

		RowLayout {
			anchors.centerIn: parent
			spacing: 8

			Rectangle {
				Layout.preferredWidth: 10
				Layout.preferredHeight: 10
				// A square to stop, a circle to start: the two glyphs every
				// recorder has taught.
				radius: root.live ? 2 : 5
				color: Theme.red
			}

			Text {
				text: root.live ? "Stop and save" : "Start recording"
				color: Theme.fg
				font.family: Theme.fontFamily
				font.pixelSize: Theme.fontText
			}

			Text {
				text: "Enter"
				color: Theme.dim
				font.family: Theme.fontFamily
				font.pixelSize: 10
			}
		}

		MouseArea {
			id: button

			anchors.fill: parent
			hoverEnabled: true
			cursorShape: Qt.PointingHandCursor
			onClicked: root.act()
		}
	}

	Text {
		Layout.fillWidth: true
		text: "Computer audio and mic, saved to ~/Music/Recordings"
		color: Theme.dim
		font.family: Theme.fontFamily
		font.pixelSize: 10
		wrapMode: Text.Wrap
	}
}
