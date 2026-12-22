//@ pragma UseQApplication

import Quickshell
import Quickshell.Io
import qs
import qs.bar
import qs.modules

// Status bar for Hyprland, replacing waybar. See ~/dotfiles/quickshell.
ShellRoot {
	Bar {}

	// Not part of the bar: a panel opens on the focused monitor, which is not
	// necessarily the one whose bar was clicked, and super+A can summon the
	// usage one without the bar being involved at all.
	AgentUsagePanel {}
	WeatherPanel {}
	CalendarPanel {}
	NotificationsPanel {}
	MediaPanel {}
	EmojiPanel {}

	// The two that replaced walker. Neither is a bar module and neither ever will
	// be: they are summoned by a keybind from anywhere and have nothing worth a
	// permanent glyph.
	LauncherPanel {}
	KeybindsPanel {}

	// Same again, and for the same reason: neither writing a reminder nor
	// reading the pending list is worth a permanent glyph in the bar. Two
	// windows over one singleton -- see ReminderState.qml.
	ReminderPanel {}
	ReminderListPanel {}

	// Not a card either, and not even the shape of one: it covers the screen to
	// preview a wallpaper at the size it will be used. Reached from the launcher
	// only -- see WallpaperPanel.qml.
	WallpaperPanel {}

	// The shutdown confirm, which is the only thing the three power entries in
	// the launcher put on screen -- see PowerState.qml.
	PowerPanel {}

	AudioDevicesPanel {}
	NetworkPanel {}
	BluetoothPanel {}
	KeyboardLayoutPanel {}
	PerformancePanel {}
	BatteryPanel {}
	DisplayPanel {}
	AudioRecorderPanel {}

	// Neither is a panel: both show themselves rather than being opened, and
	// neither may take the keyboard.
	VolumeOsd {}
	NotificationPopups {}
	MicMutedBadge {}

	// The area picker the screenshot and screen-record binds wait on. Not a
	// panel either: it covers every screen and answers the script that raised
	// it instead of being toggled. See SelectionState.qml.
	SelectionOverlay {}

	// `qs ipc call <panel> toggle`, which is what super+A, super+B, super+C and
	// super+N run.
	// Hyprland binds are the only sensible place for a global shortcut here —
	// the wlr global-shortcuts protocol would need a portal Hyprland does not
	// wire up to its own keybind config.
	//
	// A new handler here wants two things outside this file: the `bind(...)` in
	// hyprland.lua, and a desktop entry in ~/dotfiles/panels, which is what
	// puts the panel in the launcher under its own name. See panels/README.md.
	// Called by select-area.sh, never by a bind or the launcher: on its own it
	// would raise a picker whose answer nobody is waiting for. `windows` is
	// JSON, `result` the fifo the answer goes to.
	IpcHandler {
		target: "selection"

		function start(windows: string, result: string): void {
			SelectionState.start(windows, result);
		}
	}

	IpcHandler {
		target: "agentUsage"

		function toggle(): void {
			AgentUsageState.toggle();
		}
	}

	// One target, one panel, two ways in: `qs ipc call audio inputs` / `…
	// outputs` open it with the cursor in that section, which is what super+I
	// and super+O run.
	IpcHandler {
		target: "audio"

		function inputs(): void {
			AudioState.toggleInputs();
		}

		function outputs(): void {
			AudioState.toggleOutputs();
		}
	}

	// alt+space is a Hyprland bind rather than an xkb option: `cycle` flips the
	// layout, and the picker panel reads the same list `toggle` raises.
	IpcHandler {
		target: "keyboard"

		function toggle(): void {
			KeyboardState.toggle();
		}

		function cycle(): void {
			KeyboardState.cycle();
		}
	}

	IpcHandler {
		target: "notifications"

		function toggle(): void {
			NotificationsState.toggle();
		}
	}

	// super+shift+N and super+ctrl+N. One target, two panels: `toggle` writes a
	// reminder, `list` shows what is pending. `snooze` is the odd one out and
	// is not bound to anything -- it is how reminder-notify.sh hands a pressed
	// snooze button back to the shell, minutes as a string because that is what
	// an IPC argument is.
	IpcHandler {
		target: "reminder"

		function toggle(): void {
			ReminderState.toggle();
		}

		function list(): void {
			ReminderState.toggleList();
		}

		function snooze(message: string, minutes: string): void {
			ReminderState.snooze(message, minutes);
		}
	}

	// super+E. Not a bar module -- there is nothing about the emoji picker worth
	// a permanent glyph -- so the keybind and the launcher entry are the only
	// ways in.
	IpcHandler {
		target: "emoji"

		function toggle(): void {
			EmojiState.toggle();
		}
	}

	// super+SPACE and super+V. One panel, two ways in: `clipboard` opens it
	// already switched to the history, which is what the `:` prefix does from
	// the keyboard. Both are toggles, so the key that opened it closes it.
	IpcHandler {
		target: "launcher"

		function toggle(): void {
			LauncherState.toggle();
		}

		function clipboard(): void {
			LauncherState.toggleClipboard();
		}
	}

	// The wallpaper picker. No keybind and no bar module: changing the wallpaper
	// is a thing done once in a while, so the launcher entry is the only way in
	// and the only one it was asked for.
	IpcHandler {
		target: "wallpaper"

		function toggle(): void {
			WallpaperState.toggle();
		}
	}

	// super+shift+slash. Lists every bind on the system and runs the one that
	// is chosen, so it doubles as a command palette.
	IpcHandler {
		target: "keybinds"

		function toggle(): void {
			KeybindsState.toggle();
		}
	}

	// super+X. The chevron's click, from the keyboard. Opened this way the
	// extras stay out until toggled again: the fold-away timer in Bar.qml only
	// starts when the pointer leaves the bar, and a keybind never put it there.
	IpcHandler {
		target: "extras"

		function toggle(): void {
			BarState.extrasVisible = !BarState.extrasVisible;
		}
	}

	IpcHandler {
		target: "media"

		function toggle(): void {
			MediaState.toggle();
		}
	}

	IpcHandler {
		target: "weather"

		function toggle(): void {
			WeatherState.toggle();
		}
	}

	IpcHandler {
		target: "calendar"

		function toggle(): void {
			CalendarState.toggle();
		}
	}

	IpcHandler {
		target: "battery"

		function toggle(): void {
			BatteryState.toggle();
		}
	}

	// No screen to pass: a keybind has none, so the panel opens pointed at the
	// focused monitor. Clicking the bar module names the screen its bar is on.
	IpcHandler {
		target: "display"

		function toggle(): void {
			DisplayState.toggle("");
		}
	}

	IpcHandler {
		target: "network"

		function toggle(): void {
			NetworkState.toggle();
		}
	}

	IpcHandler {
		target: "bluetooth"

		function toggle(): void {
			BluetoothState.toggle();
		}
	}

	IpcHandler {
		target: "performance"

		function toggle(): void {
			PerformanceState.toggle();
		}
	}

	// The one handler here that opens nothing: it flips the blue-light filter,
	// which is a setting rather than a card, and the only thing it puts on
	// screen is the bar glyph that says it is on. It still wants the desktop
	// entry in ~/dotfiles/panels — being reachable by name from the launcher is
	// the whole point of a toggle with no keybind.
	IpcHandler {
		target: "nightLight"

		function toggle(): void {
			NightLightState.toggle();
		}
	}

	// Lock, suspend, restart and shut down, reached by name from the launcher
	// and from nowhere else: there is no bar module and no keybind of their own
	// here (super+Escape already locks, straight to hyprlock). `shutdown` and
	// `reboot` are the odd functions out and the reason the other two are here
	// at all -- they open a confirm card instead of taking the machine down.
	// See PowerState.qml.
	IpcHandler {
		target: "power"

		function lock(): void {
			PowerState.lock();
		}

		function suspend(): void {
			PowerState.suspend();
		}

		function reboot(): void {
			PowerState.reboot();
		}

		function shutdown(): void {
			PowerState.shutdown();
		}
	}

	// The other one that opens nothing: it holds a logind idle inhibitor for as
	// long as it is on, so the screen stays up and the machine stays awake. The
	// bar mug is always there to click, but the launcher entry is what the
	// toggle was asked for -- it has no keybind.
	IpcHandler {
		target: "keepAwake"

		function toggle(): void {
			KeepAwakeState.toggle();
		}
	}

	// The audio recorder panel, for super+U and the launcher entry. `record`
	// skips the panel and toggles the recording outright, for a bind or script
	// that wants the old one-key behaviour.
	IpcHandler {
		target: "audioRecorder"

		function toggle(): void {
			AudioRecorderState.toggle();
		}

		function record(): void {
			AudioRecorderState.toggleRecording();
		}	}
}
