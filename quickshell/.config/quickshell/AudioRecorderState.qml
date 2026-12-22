pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.components

// The audio recorder as the shell sees it: whether audio-record.sh is running,
// since when, and a rolling history of how loud what it is capturing is. A
// singleton because every monitor's bar draws the wave, and one history fed
// once keeps them in step instead of each sampling its own.
//
// The level comes from PipeWire's own peak meters on the default sink and
// source, the same two @DEFAULT_MONITOR@ / @DEFAULT_SOURCE@ ffmpeg was started
// on, rather than from ffmpeg: getting levels out of ffmpeg means a second
// output in its filter graph and a file or pipe for the shell to tail, where
// these are two properties to read. The one gap is a default device switched
// mid-recording, where ffmpeg keeps the old one and the meter follows the new.
Singleton {
	id: root

	readonly property bool running: status.data.audio ?? false
	readonly property int startedAt: status.data.audioStart ?? 0
	// The screen recorder shares the poll so the bar module needs no second one.
	readonly property bool screenRecording: status.data.screen ?? false

	// Seconds since the recording started, ticked by `clock` below.
	property int elapsed: 0
	readonly property string elapsedText: {
		const h = Math.floor(elapsed / 3600);
		const m = Math.floor(elapsed % 3600 / 60);
		const s = elapsed % 60;
		const mmss = `${String(m).padStart(h ? 2 : 1, "0")}:${String(s).padStart(2, "0")}`;
		return h ? `${h}:${mmss}` : mmss;
	}

	// 0..1, newest last. 120 samples at 50ms is six seconds of graph in the
	// hover card; the bar wave only reads the last few.
	readonly property int historyLength: 120
	property var history: new Array(historyLength).fill(0)
	readonly property real level: history[historyLength - 1]

	// Optimistic: the poll takes up to a second to see ffmpeg gone, and a stop
	// button that stays up after being pressed reads as a press that missed.
	property bool stopping: false
	onRunningChanged: {
		stopping = false;
		history = new Array(historyLength).fill(0);
	}

	// The recorder panel (super+U, the launcher, a click on the bar wave).
	// Enter there is the start and the stop, so the panel is the one place to
	// both check the input is live and act on it.
	property bool panelOpen: false

	function toggle(): void {
		panelOpen = !panelOpen;
	}

	function close(): void {
		panelOpen = false;
	}

	// Metering whenever there is someone to look at it: while recording, and
	// while the panel is up, so the graph doubles as a mic check before a
	// recording starts. The meters' own capture streams are stream.monitor,
	// which the call detection below leaves out.
	readonly property bool metering: running || panelOpen

	function toggleRecording(): void {
		if (running)
			stopping = true;
		Quickshell.execDetached([`${Paths.home}/.config/scripts/audio-record.sh`]);
		// Pick up a fresh start without waiting out the poll.
		pollSoon.restart();
	}

	// Call detection. Joining a call is an app opening a capture stream on the
	// microphone, so any such stream counts, by app rather than by window:
	// Brave is one "Brave" for every tab, so a site that merely asks for the
	// mic prompts too, which is the accepted price of not matching titles.
	// Left out are the streams that are not someone listening to the mic:
	// this recorder's own ffmpeg, the peak meters above (stream.monitor), any
	// capture of an output (stream.capture.sink), and the Bluetooth stack's
	// internal plumbing, which has a media.class of its own.
	//
	// A node's properties stay empty until it is tracked, so every recording
	// stream is bound below and the filter re-runs as their properties land.
	readonly property var inStreams: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink)
	readonly property var callStreams: inStreams.filter(n => {
		const p = n.properties ?? {};
		return p["media.class"] === "Stream/Input/Audio" && p["application.process.binary"] !== "ffmpeg" && p["stream.monitor"] !== "true" && p["stream.capture.sink"] !== "true";
	})
	readonly property bool inCall: callStreams.length > 0

	// One question per call: it is asked once the capture has held for a few
	// seconds (a permission check or a mic test opens and drops one at once),
	// and not again until every capture has closed, so declining is final for
	// that call and stopping a recording mid-call does not bring it back.
	PwObjectTracker {
		objects: root.inStreams
	}

	property bool asked: false
	onInCallChanged: {
		if (inCall) {
			callSettle.restart();
			callEnd.stop();
		} else {
			asked = false;
			if (running)
				callEnd.restart();
		}
	}

	// The other end of a call: every capture closed while a recording runs,
	// and still closed ten seconds later, offers to stop it. Ten seconds is
	// for apps that drop the mic for a moment (a device switch, a reconnect);
	// one that releases it on mute will still ask mid-call, which is harmless
	// since it only asks. Any recording counts, not only one started from the
	// call prompt: a recording that outlives the call is the same mistake
	// however it was started.
	Timer {
		id: callEnd

		interval: 10000
		onTriggered: {
			if (!root.inCall && root.running)
				Quickshell.execDetached([`${Paths.home}/.config/scripts/audio-record.sh`, "--ask-stop"]);
		}
	}

	Timer {
		id: callSettle

		interval: 3000
		onTriggered: {
			if (!root.inCall || root.asked || root.running)
				return;
			root.asked = true;
			const p = root.callStreams[0].properties ?? {};
			const app = p["application.name"] || p["node.name"] || "An app";
			Quickshell.execDetached([`${Paths.home}/.config/scripts/audio-record.sh`, "--ask", app]);
		}
	}

	JsonScript {
		id: status

		command: [`${Paths.scripts}/recording.sh`]
		intervalMs: 1000
	}

	Timer {
		id: pollSoon

		interval: 300
		onTriggered: status.refresh()
	}

	PwObjectTracker {
		objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
	}

	PwNodePeakMonitor {
		id: sinkPeak

		node: Pipewire.defaultAudioSink
		enabled: root.metering
	}

	PwNodePeakMonitor {
		id: sourcePeak

		node: Pipewire.defaultAudioSource
		enabled: root.metering
	}

	// PipeWire reports peaks cube-root scaled, the same curve as its volume
	// sliders (a -37 dB mic hiss reads 0.23), so 60*log10 turns one back into
	// dB. The -36..-4 dB window was set on this desk: the OBSBOT's room noise
	// sits at -37 dB and must read as silence, and speech from either side of
	// a call lands around -20 to -10, mid-height and up.
	function toUnit(peak: real): real {
		if (peak <= 0)
			return 0;
		return Math.max(0, Math.min(1, (60 * Math.log10(peak) + 36) / 32));
	}

	Timer {
		interval: 50
		running: root.metering
		repeat: true
		onTriggered: {
			const h = root.history.slice(1);
			h.push(root.toUnit(Math.max(sinkPeak.peak, sourcePeak.peak)));
			root.history = h;
		}
	}

	Timer {
		id: clock

		interval: 1000
		running: root.running
		repeat: true
		triggeredOnStart: true
		onTriggered: root.elapsed = Math.max(0, Math.floor(Date.now() / 1000) - root.startedAt)
	}
}
