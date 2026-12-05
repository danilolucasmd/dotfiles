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
// outboard when both are up. Clicking runs the same script as the key, so the
// unmute chime plays either way.
BarItem {
	id: root

	property bool afterIndicator: false

	leftMargin: afterIndicator ? 8 : 0

	active: AudioState.allSourcesMuted
	tooltip: "Microphones muted, click to unmute"

	onClicked: unmute.running = true

	BarText {
		text: "󰍭"
		color: Theme.red
		font.pixelSize: Theme.fontIcon
	}

	Process {
		id: unmute

		command: [`${Quickshell.env("HOME")}/.config/sounds/scripts/toggle-mic.sh`]
	}
}
