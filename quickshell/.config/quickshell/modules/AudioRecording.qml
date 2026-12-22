import QtQuick
import Quickshell
import qs
import qs.components

// The audio recorder: a live three-bar wave while audio-record.sh runs.
// Bar.qml hangs it off the mic-mute glyph, outboard of the screen-recording
// dot, so each recorder has a slot of its own and the dot still appears on a
// hover of the centre while audio is recording.
//
// Hovering the centre of the bar shows it while idle as well, as a dimmed
// still wave. Clicking it either way opens the recorder panel, as super+U does.
//
// Hovering the live wave opens a card instead of a tooltip: the last six
// seconds as a graph, the elapsed time, and a stop button. The stop lives there
// rather than on a click of the wave for the same reason the dot does not stop
// a screen recording: a stray click on the bar should never end a meeting take.
BarItem {
	id: root

	property bool afterIndicator: false
	property bool revealed: false
	readonly property bool audioNow: AudioRecorderState.running

	leftMargin: afterIndicator ? 8 : 0
	active: audioNow || revealed
	tooltip: audioNow ? "" : "Audio recorder"
	highlighted: AudioRecorderState.panelOpen

	onClicked: AudioRecorderState.toggle()

	AudioWave {
		color: root.audioNow ? Theme.red : Theme.dim
		still: !root.audioNow
	}

	// The card has to survive the pointer crossing the 4px gap between the bar
	// and itself, or the stop button could never be reached; the grace timer is
	// that crossing.
	readonly property bool hot: hovered || cardHover.hovered
	onHotChanged: if (!hot)
		grace.restart()

	Timer {
		id: grace

		interval: 250
	}

	PopupWindow {
		anchor.item: root
		anchor.rect.width: root.width
		anchor.rect.height: root.height + 4
		anchor.edges: Edges.Bottom
		anchor.gravity: Edges.Bottom
		anchor.adjustment: PopupAdjustment.SlideX

		visible: root.audioNow && !AudioRecorderState.stopping && !AudioRecorderState.panelOpen && (root.hot || grace.running)
		color: "transparent"
		implicitWidth: card.width
		implicitHeight: card.height

		Rectangle {
			id: card

			width: body.width + 28
			height: body.height + 24
			radius: 8
			color: Theme.tooltipBg
			border.width: 1
			border.color: Theme.tooltipBorder

			HoverHandler {
				id: cardHover
			}

			Column {
				id: body

				anchors.centerIn: parent
				spacing: 12

				Item {
					width: graph.width
					height: title.height

					Text {
						id: title

						text: "Recording audio"
						color: Theme.dim
						font.family: Theme.fontFamily
						font.pixelSize: Theme.fontText
					}

					Text {
						anchors.right: parent.right
						anchors.baseline: title.baseline
						text: AudioRecorderState.elapsedText
						color: Theme.fg
						font.family: Theme.fontFamily
						font.pixelSize: 15
						font.bold: true
					}
				}

				// One bar per 50ms sample, mirrored about the middle so it reads
				// as a waveform rather than a bar chart. Oldest on the left.
				Row {
					id: graph

					height: 48
					spacing: 1

					Repeater {
						model: AudioRecorderState.historyLength

						Rectangle {
							required property int index

							anchors.verticalCenter: parent.verticalCenter
							width: 1
							height: Math.max(1, graph.height * AudioRecorderState.history[index])
							color: Theme.red
						}
					}
				}

				Rectangle {
					width: graph.width
					height: 30
					radius: 6
					color: stopMouse.containsMouse ? Theme.tooltipBorder : Theme.bg

					Row {
						anchors.centerIn: parent
						spacing: 8

						Rectangle {
							anchors.verticalCenter: parent.verticalCenter
							width: 10
							height: 10
							radius: 2
							color: Theme.red
						}

						Text {
							anchors.verticalCenter: parent.verticalCenter
							text: "Stop and save"
							color: Theme.fg
							font.family: Theme.fontFamily
							font.pixelSize: Theme.fontText
						}
					}

					MouseArea {
						id: stopMouse

						anchors.fill: parent
						hoverEnabled: true
						cursorShape: Qt.PointingHandCursor
						onClicked: AudioRecorderState.toggleRecording()
					}
				}
			}
		}
	}
}
