import Quickshell
import Quickshell.Io
import qs
import qs.components

// Visible only while every input is muted, which is the state the mute key
// (toggle-mic.sh) puts them all in. "Every" rather than the default source:
// apps like Discord hold their own input, so a muted default with a live
// headset mic is not muted, and the glyph would be lying if it showed then.
//
// Bar.qml hangs it off the recording dot, which is zero-width while nothing is
// recording, so the glyph takes the dot's place beside the mug and only steps
// outboard when both are up. The audio recorder's wave hangs off this one
// in turn (AudioRecording.qml). Clicking runs the same script as the key, so the
// unmute chime plays either way.
//
// Hovering the centre of the bar shows it while live as well, as a dimmed
// open mic, so the click can mute as well as unmute.
BarItem {
	id: root

	property bool afterIndicator: false
	property bool revealed: false

	leftMargin: afterIndicator ? 8 : 0

	active: AudioState.allSourcesMuted || revealed
	tooltip: AudioState.allSourcesMuted ? "Microphones muted, click to unmute" : "Microphones live, click to mute"

	onClicked: toggleMic.running = true

	BarText {
		text: AudioState.allSourcesMuted ? "󰍭" : "󰍬"
		color: AudioState.allSourcesMuted ? Theme.red : Theme.dim
		font.pixelSize: Theme.fontIcon
	}

	Process {
		id: toggleMic

		command: [`${Quickshell.env("HOME")}/.config/sounds/scripts/toggle-mic.sh`]
	}
}
