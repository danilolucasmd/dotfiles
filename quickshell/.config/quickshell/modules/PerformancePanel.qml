import QtQuick
import QtQuick.Layouts
import qs
import qs.components

// The performance panel, opened by clicking the bar module or by super+P.
//
// Four subsystems, one meter each, in the order they get blamed: processor,
// graphics, memory, disk. The meter is the same language the usage and battery
// panels speak -- a filled track with the number over it -- because the
// question here is the same one those ask, which is how much of a fixed thing
// is gone.
//
// Under each meter is the line the meter cannot say: what it is clocked at,
// how hot it is, what it is moving. Those are the readings you go looking for
// once the bar glyph has changed colour, and the reason this is a panel rather
// than a tooltip.
//
// It is not btop and does not try to be -- there is no process list here. What
// is running is a question with a whole terminal application already dedicated
// to it; what the machine is doing is a question worth answering in a glance.
Panel {
	id: root

	open: PerformanceState.panelOpen
	onDismissed: PerformanceState.close()
	onRefreshRequested: PerformanceState.refresh()
	// The panel claims R for itself; everything else arrives here, and the only
	// thing this one wants is the key that starts and cancels the disk test.
	onKeyPressed: event => {
		if (event.key === Qt.Key_D) {
			PerformanceState.toggleDiskTest();
			event.accepted = true;
		}
	}

	// The module sits in the bar's right cluster, so the panel drops from the
	// same corner rather than from the middle of the screen.
	anchors.right: true
	margins.right: 8

	// Green below the first threshold, amber between, red above. The meters
	// ramp on the figure they are drawing rather than on the subsystem's
	// pressure: a meter is answering "how much is left", and a processor at
	// 96% has very little left even though nothing is wrong with it.
	function ramp(value: real, warm: real, hot: real): color {
		const l = PerformanceState.level(value, warm, hot);
		return l >= 2 ? Theme.red : l >= 1 ? Theme.yellow : Theme.green;
	}

	// Temperatures colour on their own thresholds wherever they are printed,
	// so a cool chip's temperature reads as ordinary text and a hot one does
	// not have to be hunted for.
	function tempColor(celsius: real, warm: real, hot: real): color {
		const l = PerformanceState.level(celsius, warm, hot);
		return l >= 2 ? Theme.red : l >= 1 ? Theme.yellow : Theme.dim;
	}

	// One of the two disk-test cells: the figure once the phase measuring it
	// has run at all, and a dash before that -- a zero would be a claim about
	// the drive. The figure appears after the phase's first pass and is revised
	// by each one after it, so the number moves while the bar does.
	function testValue(bytesPerSecond: real): string {
		return bytesPerSecond > 0 ? PerformanceState.formatDiskSpeed(bytesPerSecond) : "—";
	}

	RowLayout {
		Layout.fillWidth: true
		spacing: 8

		BarText {
			text: "Performance"
			font.pixelSize: 13
			font.weight: Font.DemiBold
		}

		Item {
			Layout.fillWidth: true
		}

		BarText {
			text: {
				const up = PerformanceState.formatUptime(PerformanceState.stats.uptime ?? 0);
				return up ? `up ${up}` : "";
			}
			color: Theme.dim
		}
	}

	BarText {
		Layout.fillWidth: true
		visible: !PerformanceState.available

		text: "No reading yet."
		color: Theme.dim
		wrapMode: Text.Wrap
	}

	// ------------------------------------------------------------------
	// CPU
	// ------------------------------------------------------------------

	Section {
		visible: PerformanceState.available

		icon: "󰻠"
		label: "CPU"
		// The chip, the way the GPU section names its card. The clock goes on
		// the line below with the load average: it is a live figure and this
		// slot is the one that elides.
		detail: PerformanceState.cpuName
		value: PerformanceState.cpuUsage
		// 100% is a compile, not a fault, so the first band is wide and the
		// red one only opens where the machine has genuinely run out of
		// processor to give.
		accent: root.ramp(PerformanceState.cpuUsage, PerformanceState.usageWarm, PerformanceState.usageHot)

		// One bar per core. The aggregate hides the case this is here for: a
		// single-threaded job pinning one core of six reads as 17% on the
		// meter above and as one full column here.
		RowLayout {
			Layout.fillWidth: true
			Layout.topMargin: 2
			spacing: 3

			Repeater {
				model: PerformanceState.coreUsage

				delegate: Rectangle {
					required property real modelData

					Layout.fillWidth: true
					implicitHeight: 14

					radius: 2
					color: Theme.track

					Rectangle {
						anchors.left: parent.left
						anchors.right: parent.right
						anchors.bottom: parent.bottom

						height: Math.max(2, Math.min(1, parent.modelData / 100) * parent.height)
						radius: parent.radius
						color: root.ramp(parent.modelData, PerformanceState.usageWarm, PerformanceState.usageHot)

						Behavior on height {
							NumberAnimation {
								duration: 250
								easing.type: Easing.OutCubic
							}
						}
					}
				}
			}
		}

		RowLayout {
			Layout.fillWidth: true
			spacing: 8

			BarText {
				Layout.fillWidth: true

				// No core count: the strip above is a bar per core, so it is
				// already there to be counted.
				text: {
					const s = PerformanceState;
					const load = s.cpu.load ?? [];
					const parts = [];
					const f = s.formatFreq(s.cpu.freq ?? 0);
					if (f)
						parts.push(f);
					if (load.length === 3)
						parts.push(`load ${load[0].toFixed(2)} ${load[1].toFixed(2)} ${load[2].toFixed(2)}`);
					return parts.join(" · ");
				}
				color: Theme.dim
				elide: Text.ElideRight
			}

			BarText {
				visible: text !== ""
				text: PerformanceState.formatTemp(PerformanceState.cpu.temp ?? 0)
				color: root.tempColor(PerformanceState.cpu.temp ?? 0, PerformanceState.cpuTempWarm, PerformanceState.cpuTempHot)
			}
		}
	}

	// ------------------------------------------------------------------
	// GPU
	// ------------------------------------------------------------------

	Section {
		visible: PerformanceState.gpuPresent

		icon: "󰢮"
		label: "GPU"
		detail: PerformanceState.gpu?.name ?? ""
		value: PerformanceState.gpu?.util ?? 0
		accent: root.ramp(PerformanceState.gpu?.util ?? 0, PerformanceState.usageWarm, PerformanceState.usageHot)

		// Video memory is the one that actually runs out, and it runs out
		// abruptly -- a scene that no longer fits does not slow down, it
		// starts swapping over the PCIe bus. So it gets a meter of its own
		// rather than a figure in the detail line.
		Meter {
			Layout.topMargin: 2

			value: PerformanceState.gpuMemPercent
			accent: root.ramp(PerformanceState.gpuMemPercent, PerformanceState.vramWarm, PerformanceState.vramHot)
			// Thinner than the section's own meter: this is the subsidiary
			// reading, and two identical bars would read as two equals.
			implicitHeight: 4
		}

		RowLayout {
			Layout.fillWidth: true
			spacing: 8

			BarText {
				Layout.fillWidth: true

				text: {
					const g = PerformanceState.gpu;
					if (!g)
						return "";
					return `vram ${PerformanceState.formatBytes(g.memUsed ?? 0, 1)} / ${PerformanceState.formatBytes(g.memTotal ?? 0, 1)}`;
				}
				color: Theme.dim
				elide: Text.ElideRight
			}

			// Only what the card reports. A fan reading of null is a card with
			// no tachometer, which is a different thing from a stopped fan --
			// and a stopped fan is worth showing, because on this card zero
			// below 60°C is the fan-stop curve working rather than a fault.
			BarText {
				visible: PerformanceState.gpu?.fan !== null && PerformanceState.gpu?.fan !== undefined
				text: `󰈐 ${Math.round(PerformanceState.gpu?.fan ?? 0)}%`
				color: Theme.dim
			}

			BarText {
				visible: text !== ""
				text: PerformanceState.formatTemp(PerformanceState.gpu?.temp ?? 0)
				color: root.tempColor(PerformanceState.gpu?.temp ?? 0, PerformanceState.gpuTempWarm, PerformanceState.gpuTempHot)
			}
		}

		BarText {
			Layout.fillWidth: true

			text: {
				const g = PerformanceState.gpu;
				if (!g)
					return "";
				const parts = [];
				if (g.power !== null && g.power !== undefined)
					parts.push(g.powerLimit ? `${Math.round(g.power)} W / ${Math.round(g.powerLimit)} W` : `${Math.round(g.power)} W`);
				if (g.clockSm)
					parts.push(`core ${PerformanceState.formatFreq(g.clockSm)}`);
				// The link the card negotiated *now*, which idles down to gen 1
				// on a desktop and only says something is wrong if it stays
				// there under load.
				if (g.pcieGen && g.pcieWidth)
					parts.push(`PCIe ${g.pcieGen}.0 ×${g.pcieWidth}`);
				return parts.join(" · ");
			}
			color: Theme.dim
			elide: Text.ElideRight
		}
	}

	// ------------------------------------------------------------------
	// Memory
	// ------------------------------------------------------------------

	Section {
		visible: PerformanceState.available

		// md-memory. It is another chip rather than a RAM stick, so it is the
		// weakest of the four here -- at 16px it is not far off the CPU glyph
		// three rows up. Font Awesome has an actual DIMM that reads better,
		// but every other glyph in this shell is Material Design, and one
		// foreign icon in a column of them is more obvious than a chip that
		// could have been a slightly different chip. The label beside it says
		// RAM, which is the part doing the real work.
		icon: "󰍛"
		label: "RAM"
		detail: `${PerformanceState.formatBytes(PerformanceState.memUsed, 1)} / ${PerformanceState.formatBytes(PerformanceState.mem.total ?? 0, 1)}`
		value: PerformanceState.memPercent
		accent: root.ramp(PerformanceState.memPercent, PerformanceState.memWarm, PerformanceState.memHot)

		// The sticks, which never change: two lines like the GPU, so the live
		// figures below keep a line of their own instead of eliding behind a
		// part number.
		BarText {
			Layout.fillWidth: true

			text: {
				const m = PerformanceState.mem;
				const parts = [];
				// "DDR4-3000", the JEDEC spelling fastfetch also prints. The
				// number is MT/s, not MHz: DDR moves two transfers a clock, so
				// this kit's clock is 1500 MHz.
				if (m.speed > 0) {
					let speed = m.type ? `${m.type}-${m.speed}` : `${m.speed} MT/s`;
					if (m.rated > m.speed)
						speed += ` (rated ${m.rated})`;
					parts.push(speed);
				}
				if (m.sticks > 0)
					parts.push(m.stickSize > 0 ? `${m.sticks} × ${PerformanceState.formatBytes(m.stickSize, 0)}` : `${m.sticks} sticks`);
				// "A-DATA Technology" is what SMBIOS says; the first word is
				// what is printed on the heat spreader.
				if (m.maker)
					parts.push(m.maker.replace(/,? (Technology|Corporation|Corp\.?|Inc\.?|Co\.?,? Ltd\.?|Ltd\.?)$/i, ""));
				if (m.rank === 1)
					parts.push("single rank");
				else if (m.rank === 2)
					parts.push("dual rank");
				else if (m.rank > 2)
					parts.push(`${m.rank} rank`);
				return parts.join(" · ");
			}
			// Running below the sticks' rating is XMP or EXPO left off in the
			// firmware: memory paid for and not used, and the one hardware
			// fact on this line that is worth a colour.
			color: PerformanceState.mem.rated > PerformanceState.mem.speed ? Theme.yellow : Theme.dim
			elide: Text.ElideRight
			visible: text !== ""
		}

		RowLayout {
			Layout.fillWidth: true
			spacing: 8

			BarText {
				Layout.fillWidth: true

				text: {
					const s = PerformanceState;
					const parts = [`cache ${s.formatBytes(s.mem.cached ?? 0, 1)}`];
					if (s.mem.swapTotal > 0) {
						let swap = `swap ${s.formatBytes(s.swapUsed, 1)} / ${s.formatBytes(s.mem.swapTotal, 1)}`;
						// Only while pages are actually moving: a full swap
						// that nothing is reading back is free, and a pair of
						// zero rates would crowd the line for nothing.
						if (s.swapInRate > 0 || s.swapOutRate > 0)
							swap += ` ↓${s.formatRate(s.swapInRate)} ↑${s.formatRate(s.swapOutRate)}`;
						parts.push(swap);
					}
					return parts.join(" · ");
				}
				// Swap moving is the moment memory pressure stops being
				// theoretical; swap merely occupied is still worth a mention.
				color: PerformanceState.swapInRate > 0 || PerformanceState.swapOutRate > 0 ? Theme.red : PerformanceState.swapUsed > 0 ? Theme.yellow : Theme.dim
				elide: Text.ElideRight
			}

			// Right-aligned like the temperatures, and coloured on the same
			// terms: ordinary text while nothing is waiting on memory.
			BarText {
				visible: PerformanceState.mem.stall !== undefined && PerformanceState.mem.stall !== null
				text: `stall ${(PerformanceState.mem.stall ?? 0).toFixed(1)}%`
				color: root.tempColor(PerformanceState.mem.stall ?? 0, PerformanceState.memStallWarm, PerformanceState.memStallHot)
			}
		}
	}

	// ------------------------------------------------------------------
	// Disk
	// ------------------------------------------------------------------

	Section {
		visible: PerformanceState.available

		icon: "󰋊"
		label: "Disk"
		detail: PerformanceState.disk.name ?? ""
		value: PerformanceState.diskPercent
		accent: root.ramp(PerformanceState.diskPercent, PerformanceState.diskWarm, PerformanceState.diskHot)

		RowLayout {
			Layout.fillWidth: true
			spacing: 8

			BarText {
				Layout.fillWidth: true

				text: {
					const s = PerformanceState;
					const free = (s.disk.size ?? 0) - (s.disk.used ?? 0);
					return `${s.formatBytes(free, 0)} free of ${s.formatBytes(s.disk.size ?? 0, 0)}`;
				}
				color: Theme.dim
				elide: Text.ElideRight
			}

			BarText {
				visible: text !== ""
				// The NVMe controller's composite sensor. A SATA drive reports
				// nothing here: its temperature is behind SMART, which needs
				// root and can stall a sleeping disk for seconds.
				text: PerformanceState.formatTemp(PerformanceState.disk.temp ?? 0)
				color: root.tempColor(PerformanceState.disk.temp ?? 0, PerformanceState.diskTempWarm, PerformanceState.diskTempHot)
			}
		}

		RowLayout {
			Layout.fillWidth: true
			spacing: 12

			BarText {
				text: `󰇚 ${PerformanceState.formatRate(PerformanceState.diskRead)}`
				color: Theme.dim
			}

			BarText {
				text: `󰕒 ${PerformanceState.formatRate(PerformanceState.diskWrite)}`
				color: Theme.dim
			}

			Item {
				Layout.fillWidth: true
			}

			// Not throughput. This is the share of the interval the queue was
			// not empty, which is what pins at 100% while a drive grinds
			// through small random reads at a few megabytes a second.
			BarText {
				text: `busy ${Math.round(PerformanceState.diskBusy)}%`
				color: PerformanceState.diskBusy >= 90 ? Theme.yellow : Theme.dim
			}
		}

		// --------------------------------------------------------------
		// What the drive can do
		//
		// The rates above are what the drive is carrying, which on an idle
		// machine is nothing whatever it is worth. This is the other question
		// -- how fast is it -- and it is a button rather than another reading
		// because answering it means writing two gigabytes and reading them
		// back.
		//
		// Words rather than the 󰇚 / 󰕒 glyphs the live rates use one row up:
		// the two pairs of numbers are a different kind of thing, and at a
		// glance the labels are what says so.
		// --------------------------------------------------------------

		ColumnLayout {
			Layout.fillWidth: true
			spacing: 5

			// The live rates a row up and the test's figures are both a disk
			// speed, in the same typeface, a few pixels apart -- so at a glance
			// the second row read as a continuation of the first rather than as
			// an answer to a different question. A rule and the space around it
			// are what say otherwise: above it is what the drive is carrying,
			// below it is what it can do when asked.
			//
			// Theme.line, the same half-transparent hairline the bar divides its
			// modules with, which lands near #6d6d6d on this card. The card's own
			// #3f3f3f border colour was tried first and disappears into the
			// surface at one pixel -- a rule nobody can see is just whitespace
			// with markup around it.
			Rectangle {
				Layout.fillWidth: true
				Layout.topMargin: 8
				Layout.bottomMargin: 7

				implicitHeight: 1
				color: Theme.line
			}

			RowLayout {
				Layout.fillWidth: true
				spacing: 16

				Cell {
					label: "Read"
					value: root.testValue(PerformanceState.diskTestRead)
					// Dimmed while its own phase is running: the figure is a
					// running total that the next pass will revise, and it
					// should not read as final until it is.
					valueColor: PerformanceState.diskTestPhase === "read" ? Theme.dim : Theme.fg
				}

				Cell {
					label: "Write"
					value: root.testValue(PerformanceState.diskTestWrite)
					valueColor: PerformanceState.diskTestPhase === "write" ? Theme.dim : Theme.fg
				}
			}

			// Which drive the test actually landed on, and how much it moved.
			// The test writes into the cache directory, which is not always on
			// the drive metered above -- and when it is not, this row is the
			// figure's explanation rather than a fault.
			BarText {
				Layout.fillWidth: true
				visible: PerformanceState.diskTestDevice !== ""

				text: {
					const s = PerformanceState;
					const parts = [`${s.diskTestDevice} · ${s.diskTestMount}`];
					if (s.diskTestBytes > 0)
						parts.push(`${s.formatBytes(s.diskTestBytes, 0)} each way`);
					return parts.join(" · ");
				}
				color: Theme.dim
				elide: Text.ElideRight
			}

			// Passes done rather than a clock: the phases are bounded by how
			// much they move, so on a fast drive the bar is simply over sooner
			// instead of an estimate having to be walked back.
			Meter {
				Layout.topMargin: 2

				value: PerformanceState.diskTestProgress * 100
				accent: Theme.blue
				implicitHeight: 4
				// Kept in the layout rather than hidden, so the button
				// underneath does not jump down the card when a run starts.
				opacity: PerformanceState.diskTestRunning ? 1 : 0

				Behavior on opacity {
					NumberAnimation {
						duration: 150
					}
				}
			}

			RowLayout {
				Layout.fillWidth: true
				Layout.topMargin: 2
				spacing: 8

				Run {
					label: PerformanceState.diskTestRunning ? "Cancel" : PerformanceState.diskTestPhase !== "" ? "Test again" : "Disk test"

					onClicked: PerformanceState.toggleDiskTest()
				}

				BarText {
					Layout.fillWidth: true

					text: {
						if (PerformanceState.diskTestError !== "")
							return PerformanceState.diskTestError;
						switch (PerformanceState.diskTestPhase) {
						case "prepare":
							// Naming it rather than showing a stalled bar: the
							// data has to be incompressible or the test
							// measures the filesystem's compressor, and
							// generating it is a second of nothing happening
							// to the drive.
							return "Preparing test data…";
						case "write":
							return "Measuring write…";
						case "read":
							return "Measuring read…";
						default:
							// What a run costs, said before it is asked for. No
							// figure here, because the size is the script's to
							// decide and the row above prints the exact amount
							// once a run has been made.
							return PerformanceState.diskTestRunning ? "" : "Writes a couple of gigabytes";
						}
					}
					color: PerformanceState.diskTestError !== "" ? Theme.red : Theme.dim
					elide: Text.ElideRight
				}
			}
		}
	}

	BarText {
		Layout.fillWidth: true
		text: "d disk test · r refresh · esc close"
		horizontalAlignment: Text.AlignRight
	}

	// ------------------------------------------------------------------

	// The filled track every meter on this panel draws, including the small
	// one inside the GPU section.
	component Meter: Rectangle {
		id: meter

		property real value: 0
		property color accent: Theme.green

		Layout.fillWidth: true
		implicitHeight: 6

		radius: height / 2
		color: Theme.track

		Rectangle {
			width: Math.min(1, meter.value / 100) * meter.width
			height: meter.height
			radius: meter.radius
			color: meter.accent

			Behavior on width {
				NumberAnimation {
					duration: 250
					easing.type: Easing.OutCubic
				}
			}
		}
	}

	// A labelled figure in one of two equal columns, for the disk test's pair
	// of rates. Equal halves whatever is in them: without the fixed preferred
	// width the wider pair would take the space and the two columns would not
	// line up.
	component Cell: RowLayout {
		id: cell

		property string label: ""
		property string value: ""
		property color valueColor: Theme.fg

		Layout.fillWidth: true
		Layout.preferredWidth: 1
		spacing: 8

		BarText {
			text: cell.label
			color: Theme.dim
		}

		BarText {
			Layout.fillWidth: true

			text: cell.value
			color: cell.valueColor
			elide: Text.ElideRight
		}
	}

	// The disk test's button. The only thing on this panel that starts work
	// rather than reading something already happening, so it looks like a
	// button instead of like a row.
	component Run: Rectangle {
		id: run

		property string label: ""

		signal clicked

		implicitWidth: text.implicitWidth + 20
		implicitHeight: 26

		radius: 6
		color: hover.hovered ? Theme.tooltipBorder : Qt.darker(Theme.tooltipBorder, 1.25)

		Behavior on color {
			ColorAnimation {
				duration: 150
			}
		}

		HoverHandler {
			id: hover
		}

		MouseArea {
			anchors.fill: parent
			cursorShape: Qt.PointingHandCursor

			onClicked: run.clicked()
		}

		BarText {
			id: text

			anchors.centerIn: parent

			text: run.label
		}
	}

	// One subsystem: a header naming it, the percentage, the meter, and
	// whatever detail that subsystem has -- which differs enough between the
	// four that it goes in as children rather than as more properties.
	component Section: ColumnLayout {
		id: section

		property string icon
		property string label
		property string detail
		property real value: 0
		property color accent: Theme.green

		default property alias extra: extras.data

		Layout.fillWidth: true
		spacing: 6

		RowLayout {
			Layout.fillWidth: true
			spacing: 6

			BarText {
				text: section.icon
				color: Theme.fg
				font.pixelSize: Theme.fontIcon
			}

			BarText {
				text: section.label
				font.pixelSize: 13
				font.weight: Font.DemiBold
			}

			// Takes the slack so a long detail -- a graphics card's full model
			// name -- elides here rather than shoving the percentage off the
			// card.
			BarText {
				Layout.fillWidth: true

				text: section.detail
				color: Theme.dim
				elide: Text.ElideRight
			}

			BarText {
				text: `${Math.round(section.value)}%`
				color: section.accent
				font.pixelSize: 15
				font.weight: Font.DemiBold
			}
		}

		Meter {
			value: section.value
			accent: section.accent
		}

		ColumnLayout {
			id: extras

			Layout.fillWidth: true
			spacing: 4
		}
	}
}
