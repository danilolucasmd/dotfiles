pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// The area picker behind the screenshot and screen-record binds, which used to
// be slurp. See scripts/.config/scripts/select-area.sh for the caller's half
// and why it moved here: slurp cannot be driven from the keyboard.
//
// Everything is in global logical pixels, the space `hyprctl clients` reports
// windows in and grim and wf-recorder take a geometry in. Each monitor's
// overlay subtracts its own origin to draw.
//
// One pending selection, whichever input set it last: a window (hovered, or
// walked to with hjkl), a dragged region, or a whole monitor (F).
// It starts empty, as slurp did, until the pointer moves over a window or the
// first hjkl picks the focused one. A click or a finished drag takes it
// at once; the keyboard only ever moves it, and Enter is what takes it.
Singleton {
	id: root

	property bool active: false
	// From select-area.sh: every visible window, most recently focused first.
	// Walked with indexWhere, since a `var` property hands a JS array back as
	// a sequence wrapper that has no findIndex or forEach.
	property var windows: []
	property string resultPath: ""

	// "" (nothing yet), "window", "region" or "output".
	property string kind: ""
	property rect sel: Qt.rect(0, 0, 0, 0)
	property int windowIndex: -1
	property string output: ""

	function indexWhere(pred): int {
		for (let i = 0; i < windows.length; i++) {
			if (pred(windows[i], i))
				return i;
		}
		return -1;
	}

	function start(json: string, path: string): void {
		// A second bind while one selection is up answers the first with a
		// cancel, so its script exits rather than
		// leaving it reading a fifo nobody will ever write.
		if (active)
			finish("");

		windows = JSON.parse(json).windows;
		resultPath = path;
		kind = "";
		windowIndex = -1;
		output = "";
		active = true;
	}

	function pickWindow(i: int): void {
		const w = windows[i];
		windowIndex = i;
		kind = "window";
		sel = Qt.rect(w.x, w.y, w.w, w.h);
	}

	function pickRegion(x1: real, y1: real, x2: real, y2: real): void {
		windowIndex = -1;
		kind = "region";
		sel = Qt.rect(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1));
	}

	function windowAt(x: real, y: real): int {
		return indexWhere(w => x >= w.x && x < w.x + w.w && y >= w.y && y < w.y + w.h);
	}

	// F. Pressed again it goes back to the window it left, so a
	// mistaken press costs one more keystroke and not the selection.
	function toggleOutput(): void {
		if (kind === "output") {
			kind = "";
			if (windowIndex >= 0)
				pickWindow(windowIndex);
			return;
		}

		const name = Hyprland.focusedMonitor?.name;
		const screen = Quickshell.screens.find(s => s.name === name);
		if (!screen)
			return;
		kind = "output";
		output = screen.name;
		sel = Qt.rect(screen.x, screen.y, screen.width, screen.height);
	}

	// hjkl. The nearest window whose centre lies that way, with
	// sideways distance weighted double so h from a window goes to the one
	// level with it rather than a closer one far above. From a region or a
	// monitor it starts from that centre, and with nothing selected yet the
	// first press just picks the focused window.
	function move(dir: string): void {
		if (windows.length === 0)
			return;
		if (kind === "") {
			pickWindow(Math.max(indexWhere(w => w.focused), 0));
			return;
		}

		const cx = sel.x + sel.width / 2;
		const cy = sel.y + sel.height / 2;
		let best = -1;
		let bestScore = Infinity;
		indexWhere((w, i) => {
			if (kind === "window" && i === windowIndex)
				return false;
			const dx = w.x + w.w / 2 - cx;
			const dy = w.y + w.h / 2 - cy;
			const along = {h: -dx, l: dx, k: -dy, j: dy}[dir];
			const across = Math.abs(dir === "h" || dir === "l" ? dy : dx);
			if (along <= 0)
				return false;
			const score = along + 2 * across;
			if (score < bestScore) {
				bestScore = score;
				best = i;
			}
			return false;
		});
		if (best >= 0)
			pickWindow(best);
	}

	function confirm(): void {
		if (kind === "output") {
			finish("@" + output);
			return;
		}
		const w = Math.round(sel.width);
		const h = Math.round(sel.height);
		// A click that never moved, or a drag of a pixel, is not a selection
		// anything could want; slurp ignored those too.
		if (kind === "" || w < 2 || h < 2)
			return;
		finish(`${Math.round(sel.x)},${Math.round(sel.y)} ${w}x${h}`);
	}

	function cancel(): void {
		finish("");
	}

	// The overlay is unmapped before the answer goes out, and the layer rule
	// in hyprland.lua takes its fade-out animation away, so the frame grim
	// captures next is the screen without it.
	function finish(result: string): void {
		active = false;
		writer.command = ["sh", "-c", 'printf "%s\\n" "$1" > "$2"', "sh", result, resultPath];
		writer.running = true;
	}

	Process {
		id: writer
	}
}
