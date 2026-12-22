import QtQuick
import Quickshell
import qs
import qs.components

// Visible only while wf-recorder is running. Bar.qml parks it just off the
// right edge of the centre group, so the clock's own 16px margin is the gap
// it sits in and the module needs no margin of its own. The audio recorder has
// its own slot further out (AudioRecording.qml); the two share only the poll.
//
// Hovering the centre of the bar shows it while idle as well, as a dimmed dot
// that starts the region-or-window recording super+R does.
BarItem {
	id: root

	property bool revealed: false
	readonly property bool recordingNow: AudioRecorderState.screenRecording

	active: recordingNow || revealed
	tooltip: recordingNow ? "Recording screen" : "Click to record a region or window"

	// Only while idle: the stop is super+R again, and a dot that ended a
	// recording on a stray click would be one easy to lose a take to.
	onClicked: {
		if (!recordingNow)
			Quickshell.execDetached([`${Paths.home}/.config/scripts/screen-record.sh`]);
	}

	BarText {
		text: "\uf111"
		color: root.recordingNow ? Theme.red : Theme.dim
		font.pixelSize: 10
	}
}
