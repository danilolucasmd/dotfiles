import QtQuick
import qs

// The audio recorder's glyph: three rounded bars that move with the sound being
// captured. Each bar reads a different moment of the history rather than all of
// them the current level, which is what makes it ripple instead of pump, and
// the weights keep the middle one tallest so it holds the classic wave shape
// even in silence.
Row {
	id: root

	property color color: Theme.red
	property real maxHeight: 14
	// Drawn at a fixed level rather than live: the idle glyph a centre hover
	// reveals, which has nothing to listen to yet.
	property bool still: false

	readonly property var weights: [0.6, 1, 0.75]
	readonly property var lags: [2, 0, 1]

	spacing: 2

	Repeater {
		model: 3

		Rectangle {
			required property int index

			readonly property real sample: {
				const h = AudioRecorderState.history;
				return h[h.length - 1 - root.lags[index]];
			}

			anchors.verticalCenter: parent.verticalCenter
			width: 3
			radius: 1.5
			color: root.color
			// Never below 45% of the bar, so silence still reads as a wave and
			// the recorder as on, rather than three equal dots.
			height: Math.max(3, root.maxHeight * root.weights[index] * (root.still ? 0.65 : 0.45 + 0.55 * sample))

			Behavior on height {
				NumberAnimation {
					duration: 80
				}
			}
		}
	}
}
