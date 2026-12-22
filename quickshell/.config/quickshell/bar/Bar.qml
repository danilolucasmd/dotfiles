import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.components
import qs.modules

// One bar per screen. waybar's three groups become three anchored rows: the
// centre group is centred on the bar, not on whatever is left over between the
// other two, which is what waybar's modules-center did.
Variants {
	model: Quickshell.screens

	PanelWindow {
		required property var modelData

		screen: modelData

		anchors {
			top: true
			left: true
			right: true
		}

		implicitHeight: Theme.barHeight
		color: Theme.bg

		Item {
			id: content

			anchors.fill: parent

			// Moving the pointer off the bar tidies the extras away again.
			// A HoverHandler rather than a MouseArea: it reports the bar as
			// hovered even while the pointer sits on a module's own MouseArea,
			// and it never takes a click off one.
			HoverHandler {
				id: barHover
			}

			readonly property bool keepExtras: barHover.hovered || BarState.openMenus > 0

			// The indicators either side of the clock only show while they
			// have something to say, which leaves no way to turn one *on* from
			// the bar. Hovering the centre brings the sleeping ones out, dimmed
			// and clickable, and leaving it puts them away. Per bar rather
			// than in BarState: the pointer is only ever over one of them.
			//
			// Read off the bar's own HoverHandler and a pair of edges rather
			// than a handler on the centre items: those items are zero-width
			// while asleep, and the span has to cover them as they slide out
			// or the reveal would take itself away the moment it happened.
			readonly property real centreStart: nightLight.x - 12
			readonly property real centreEnd: micMuted.x + micMuted.width + 12
			readonly property bool centreHovered: barHover.hovered && barHover.point.position.x >= centreStart && barHover.point.position.x <= centreEnd
			property bool centreRevealed: false

			// Out at once, away after a beat, so brushing past the clock on
			// the way to the tray does not flicker them.
			onCentreHoveredChanged: {
				if (centreHovered) {
					hideCentre.stop();
					centreRevealed = true;
				} else {
					hideCentre.restart();
				}
			}

			Timer {
				id: hideCentre

				interval: 400
				onTriggered: content.centreRevealed = false
			}

			onKeepExtrasChanged: {
				if (keepExtras)
					collapse.stop();
				else
					collapse.restart();
			}

			// Leaving the bar folds the extras away, but not instantly: a hand
			// on its way to a tray icon dips off the bar all the time. Coming
			// back restarts the countdown from scratch.
			Timer {
				id: collapse

				interval: 1000
				onTriggered: BarState.extrasVisible = false
			}

			RowLayout {
				anchors.left: parent.left
				// waybar reproduced the old #workspaces group padding by
				// putting margin-left: 10px on the first button.
				anchors.leftMargin: 10
				anchors.verticalCenter: parent.verticalCenter
				spacing: 0

				Workspaces {}
			}

			RowLayout {
				id: centre

				anchors.horizontalCenter: parent.horizontalCenter
				anchors.verticalCenter: parent.verticalCenter
				spacing: 0

				Weather {}
				Clock {}
			}

			// The keep-awake mug and the recording dot sit beside the clock but
			// not *in* the centre group: anchored off its right edge rather
			// than laid out in the row, so the dot comes and goes without the
			// date and time sliding over to make room for it. The mug is
			// permanent and could have been laid out in the row, but it is the
			// thing the dot is anchored to, and a chain of anchors is easier to
			// follow than a row that one indicator hangs off the end of.
			KeepAwake {
				id: keepAwake

				anchors.left: centre.right
				// Back inside the clock's own 16px trailing margin. That margin
				// is the centre group's padding and moving it would shift the
				// group on the screen, so the mug is pulled left instead, until
				// the gap it leaves matches the one between the temperature and
				// the date on the other side of the clock -- 9px of daylight,
				// measured off the pixels rather than off the margins, since
				// what the eye sees is the gap between ink and ink.
				anchors.leftMargin: -5
				anchors.verticalCenter: parent.verticalCenter
			}

			Recording {
				id: recording

				revealed: content.centreRevealed
				anchors.left: keepAwake.right
				anchors.verticalCenter: parent.verticalCenter
			}

			MicMuted {
				id: micMuted

				revealed: content.centreRevealed
				anchors.left: recording.right
				anchors.verticalCenter: parent.verticalCenter
				afterIndicator: recording.active
			}

			// Outboard of the mic glyph rather than sharing the dot's slot, so
			// both recorders show on a centre hover at once. Stepping out by
			// the same 8px whenever anything inboard of it is up.
			AudioRecording {
				revealed: content.centreRevealed
				anchors.left: micMuted.right
				anchors.verticalCenter: parent.verticalCenter
				afterIndicator: recording.active || micMuted.active
			}

			// The other side of the centre group gets the two indicators that
			// belong to nothing in the clusters, anchored for the same reason:
			// both appear and vanish mid-session, and the clock is the one
			// thing on the bar whose position the eye actually relies on.
			//
			// Reminders takes the slot against the weather glyph and the night
			// light is pushed outboard of it, so the two of them grow leftward
			// away from the clock. That does mean a reminder arriving shifts
			// the night light glyph, which is the trade: one of the two has to
			// move when the other appears, and it may as well be the one that
			// is only ever on screen after dark.
			Reminders {
				id: reminders

				revealed: content.centreRevealed
				anchors.right: centre.left
				anchors.verticalCenter: parent.verticalCenter
			}

			NightLight {
				id: nightLight

				revealed: content.centreRevealed
				anchors.right: reminders.left
				anchors.verticalCenter: parent.verticalCenter
			}

			RowLayout {
				anchors.right: parent.right
				anchors.verticalCenter: parent.verticalCenter
				spacing: 0

				ExtrasToggle {}

				// Folded away behind the chevron: the modules worth having but
				// not worth a permanent seat. Only the tray now, which is the
				// one that grows with whatever happens to be running — network
				// moved out to a seat of its own when it got a panel.
				//
				// The group is a window onto a right-aligned row, so animating
				// the window's width slides the modules out from behind the
				// always-visible ones instead of popping them into place. The
				// cluster is anchored right, so the chevron glides left along
				// with them and nothing to the right of them moves at all.
				Item {
					id: extras

					property real openWidth: BarState.extrasVisible ? row.implicitWidth : 0

					Behavior on openWidth {
						NumberAnimation {
							duration: 200
							easing.type: Easing.OutCubic
						}
					}

					Layout.preferredWidth: openWidth
					Layout.preferredHeight: Theme.barHeight
					clip: true

					RowLayout {
						id: row

						anchors.right: parent.right
						width: implicitWidth
						height: parent.height
						spacing: 0

						Tray {}

						Divider {
							Layout.rightMargin: Theme.gap
						}
					}
				}

				// Always on screen, in the order they're glanced at.
				Media {}
				KeyboardLayout {}
				Volume {}
				Network {}
				Bluetooth {}
				Battery {}
				// The only module here that is about the screen it is drawn on
				// rather than about the machine, so it is told which one that
				// is: its wheel dims that monitor, and clicking it opens the
				// panel already pointed at it.
				Display {
					screenName: modelData.name
				}
				Performance {}
				AgentUsage {}
				Updates {}
				Notifications {}
			}
		}
	}
}
