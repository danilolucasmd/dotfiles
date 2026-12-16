import QtQuick
import QtQuick.Effects

// The login screen is the lock screen: hypr/.config/hypr/hyprlock.conf drawn
// again in QML, so booting and unlocking look like the same place. Every size
// and offset here is that file's, converted. hyprlock positions are offsets
// from the screen centre with y pointing up, and its font_size is in points
// that pango lays out at 96 dpi, so 90 is 120px; both are translated below
// rather than eyeballed, and a change there wants the same change here.
Rectangle {
	id: root

	readonly property color fg: "#dddddd"
	readonly property color failColor: "#eeff6633"
	readonly property string fontFamily: "JetBrainsMono Nerd Font"
	// Every Text sets renderType: NativeRendering. Qt Quick's default draws
	// glyphs from distance fields, unhinted and visibly thinner than the
	// FreeType rasterising pango does for hyprlock, so the same font at the
	// same size did not look like the same font.

	property bool checking: false
	property bool failed: false

	width: Screen.width
	height: Screen.height
	// What shows if the wallpaper cannot be read, which is what a missing
	// o+x on ~/.local/state looks like from here.
	color: "black"

	// sddm.login takes a session *index*, and the order of sessionModel is not
	// something to hardcode: hyprland-uwsm sorts before hyprland today, which
	// is the only reason the old `"hyprland"` (coerced to 0) launched uwsm.
	property int sessionIndex: 0
	Repeater {
		model: sessionModel
		delegate: Item {
			required property int index
			required property string file
			Component.onCompleted: if (file === config.session)
				root.sessionIndex = index
		}
	}

	Image {
		id: wallpaper
		anchors.fill: parent
		source: config.background ? "file://" + config.background : ""
		fillMode: Image.PreserveAspectCrop
		sourceSize: Qt.size(root.width, root.height)
		asynchronous: true
		visible: false
	}

	// hyprlock's blur is blur_size 7 over 3 passes, then its default
	// brightness 0.8172 and contrast 0.8916, which is where the darkening
	// comes from rather than from an overlay. MultiEffect's knobs do not map
	// onto those, so these numbers were fitted against a grim of hyprlock over
	// the same wallpaper: mean colour within 2/255, blur matched by eye.
	MultiEffect {
		anchors.fill: parent
		source: wallpaper
		autoPaddingEnabled: false
		blurEnabled: true
		blur: 1.0
		blurMax: 64
		blurMultiplier: 1.0
		brightness: -0.09
		contrast: -0.2
		opacity: wallpaper.status === Image.Ready ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: 200 } }
	}

	Item {
		id: content
		anchors.fill: parent
		opacity: 0
		Component.onCompleted: opacity = 1
		// hyprlock's fadeIn: 2 ds, linear.
		Behavior on opacity { NumberAnimation { duration: 200 } }

		Text {
			id: clock
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.verticalCenter: parent.verticalCenter
			anchors.verticalCenterOffset: -170
			color: root.fg
			font.family: root.fontFamily
			font.pixelSize: 120
			renderType: Text.NativeRendering
		}

		Text {
			id: date
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.verticalCenter: parent.verticalCenter
			anchors.verticalCenterOffset: -88
			color: root.fg
			font.family: root.fontFamily
			// 22pt is 29.3px, but pango's hinting lays it out a pixel wider:
			// measured, 30 matches hyprlock's width where 29 fell 13px short.
			font.pixelSize: 30
			renderType: Text.NativeRendering
		}

		Timer {
			interval: 1000
			running: true
			repeat: true
			triggeredOnStart: true
			onTriggered: {
				const now = new Date()
				clock.text = Qt.formatDateTime(now, "HH:mm")
				date.text = Qt.formatDateTime(now, "dddd, dd MMMM")
			}
		}

		// size = 20%, 5%; outline_thickness 3; rounding 10; no fill. hyprlock's
		// size is inside the outline, which it draws outward, so the outline
		// is added on top: 390x60 on a 1080p screen, not 384x54.
		Rectangle {
			id: field
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.verticalCenter: parent.verticalCenter
			anchors.verticalCenterOffset: 20
			width: Math.round(root.width * 0.2) + 2 * border.width
			height: Math.round(root.height * 0.05) + 2 * border.width
			radius: 10
			color: "transparent"
			border.width: 3
			border.color: root.failed ? root.failColor : root.fg
			Behavior on border.color { ColorAnimation { duration: 150 } }

			TextInput {
				id: password
				anchors.fill: parent
				focus: true
				echoMode: TextInput.Password
				readOnly: root.checking
				// The typed text is never drawn: the dots row below stands in
				// for it, the way hyprlock draws circles rather than glyphs.
				color: "transparent"
				selectionColor: "transparent"
				cursorDelegate: Item {}
				onTextChanged: if (text.length > 0) root.failed = false
				onAccepted: {
					if (text.length === 0 || root.checking)
						return
					root.checking = true
					sddm.login(config.user, text, root.sessionIndex)
				}
			}

			// dots_size 0.25 of the configured height (hyprlock's default),
			// dots_spacing 0.3 of a dot, centred; clipped so a long password
			// does not spill out of the field.
			Item {
				anchors.fill: parent
				anchors.margins: field.border.width
				clip: true

				Row {
					readonly property int dot: Math.round(root.height * 0.05 * 0.25)
					anchors.centerIn: parent
					spacing: Math.round(dot * 0.3)
					Repeater {
						model: password.length
						delegate: Rectangle {
							width: parent.dot
							height: parent.dot
							radius: width / 2
							color: root.fg
						}
					}
				}
			}

			Text {
				anchors.centerIn: parent
				visible: password.length === 0
				text: root.failed ? "Authentication failure" : "Enter Password"
				color: root.failed ? root.failColor : root.fg
				font.family: root.fontFamily
				// hyprlock sizes it from the field height; 17 is what measured
				// the same width as its "Enter Password" at 1080p.
				font.pixelSize: 17
				renderType: Text.NativeRendering
			}
		}
	}

	Connections {
		target: sddm
		function onLoginFailed() {
			root.checking = false
			root.failed = true
			password.text = ""
		}
	}

	MouseArea {
		anchors.fill: parent
		cursorShape: Qt.BlankCursor
		onPressed: (mouse) => {
			password.forceActiveFocus()
			mouse.accepted = false
		}
	}
}
