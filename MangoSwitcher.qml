pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
	id: root

	readonly property bool animate: (pluginData.animations ?? true) && !SettingsData.reduceMotion
	readonly property string scope: pluginData.switcherScope ?? "all"
	readonly property bool showPreview: pluginData.switcherPreview ?? true
	readonly property int previewWidth: 240
	readonly property int previewHeight: 150


	property var mru: []
	property bool open: false
	property bool shown: false
	property int selected: 0
	property var entries: []

	readonly property string outputName: MangoService.activeOutput || ""

	function trackFocus() {
		const wins = MangoService.windows || [];
		const ids = wins.map(w => w.id);
		let next = mru.filter(id => ids.includes(id));
		for (const id of ids) {
			if (!next.includes(id))
				next.push(id);
		}
		const focused = wins.find(w => w.is_focused);
		if (focused && !open) {
			next = next.filter(id => id !== focused.id);
			next.unshift(focused.id);
		}
		mru = next;
	}

	Connections {
		target: MangoService
		function onWindowsChanged() {
			root.trackFocus();
		}
	}

	Component.onCompleted: trackFocus()

	function buildEntries() {
		const wins = MangoService.windows || [];
		const byId = {};
		for (const w of wins)
			byId[w.id] = w;
		const out = MangoService.outputs[outputName];
		const activeTags = out && out.tags ? out.tags.filter(t => t.focused).map(t => t.tag + 1) : [];
		return mru.map(id => byId[id]).filter(w => {
			if (!w || w.is_scratchpad || w.is_namedscratchpad)
				return false;
			if (root.scope === "tag")
				return w.monitor === root.outputName && (w.tags || []).some(t => activeTags.includes(t));
			if (root.scope === "monitor")
				return w.monitor === root.outputName;
			return true;
		});
	}

	function step(delta) {
		if (!open) {
			entries = buildEntries();
			if (entries.length === 0)
				return;
			selected = entries.length > 1 ? (delta > 0 ? 1 : entries.length - 1) : 0;
			open = true;
			altWatch.running = true;
			showDelay.restart();
			return;
		}
		if (entries.length === 0)
			return;
		selected = (selected + delta + entries.length) % entries.length;
	}

	Process {
		id: altWatch
		readonly property string dir: Qt.resolvedUrl(".").toString().replace("file://", "")
		command: ["sh", "-c", 'if [ -x "$1/alt-release-watch" ]; then exec "$1/alt-release-watch"; fi; exec python3 -I "$1/alt-release-watch.py"', "sh", dir]
		stdout: SplitParser {
			onRead: line => {
				if (line.trim() === "released")
					root.commit();
			}
		}
	}

	property int pendingFocusId: -1

	Timer {
		id: showDelay
		interval: 90
		onTriggered: root.shown = root.open
	}

	Timer {
		id: focusDelay
		interval: 60
		onTriggered: {
			if (root.pendingFocusId >= 0)
				MangoService.dispatch("focusid client," + root.pendingFocusId);
			root.pendingFocusId = -1;
		}
	}

	function commit() {
		altWatch.running = false;
		if (!open)
			return;
		const w = entries[selected];
		const wasShown = shown;
		showDelay.stop();
		open = false;
		shown = false;
		if (!w)
			return;
		if (wasShown) {
			pendingFocusId = w.id;
			focusDelay.restart();
		} else {
			MangoService.dispatch("focusid client," + w.id);
		}
	}

	function cancel() {
		altWatch.running = false;
		showDelay.stop();
		open = false;
		shown = false;
	}

	property var snapshots: ({})
	property int snapshotGen: 0
	property int pendingSnapId: -1
	readonly property var focusedClient: (MangoService.windows || []).find(w => w.is_focused) || null
	readonly property int focusedId: focusedClient ? focusedClient.id : -1

	onFocusedIdChanged: {
		if (!showPreview || focusedId < 0)
			return;
		snapDelay.restart();
	}

	Timer {
		id: snapDelay
		interval: 1000
		onTriggered: root.takeSnapshot()
	}

	Timer {
		id: grabDelay
		interval: 120
		onTriggered: root.grabSnapshot()
	}

	function takeSnapshot() {
		const c = focusedClient;
		if (!c || open || !c.is_visible || c.is_minimized || c.width <= 0 || c.height <= 0)
			return;
		pendingSnapId = c.id;
		snapper.client = c;
		snapView.captureFrame();
		grabDelay.restart();
	}

	function grabSnapshot() {
		const c = snapper.client;
		if (!c || c.id !== pendingSnapId)
			return;
		const id = c.id;
		snapper.grabToImage(result => {
			const next = Object.assign({}, root.snapshots);
			next[id] = result;
			root.snapshots = next;
			root.snapshotGen++;
		}, Qt.size(snapper.width, snapper.height));
	}

	function pruneSnapshots() {
		const ids = (MangoService.windows || []).map(w => w.id);
		let changed = false;
		const next = {};
		for (const key in snapshots) {
			if (ids.includes(Number(key)))
				next[key] = snapshots[key];
			else
				changed = true;
		}
		if (changed)
			snapshots = next;
	}

	Connections {
		target: MangoService
		function onWindowsChanged() {
			root.pruneSnapshots();
		}
	}

	PanelWindow {
		id: snapWindow

		readonly property var output: root.focusedClient ? MangoService.outputs[root.focusedClient.monitor] : null

		screen: Quickshell.screens.find(sc => root.focusedClient && sc.name === root.focusedClient.monitor) || Quickshell.screens[0]
		visible: root.showPreview
		color: "transparent"
		implicitWidth: 1
		implicitHeight: 1
		mask: Region {}

		WlrLayershell.namespace: "dms:mango-switcher-snap"
		WlrLayershell.layer: WlrLayershell.Background
		WlrLayershell.exclusiveZone: 0
		WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

		anchors {
			left: true
			top: true
		}

		Item {
			id: snapper

			property var client: null
			readonly property real k: client && client.width > 0 ? Math.min(root.previewWidth / client.width, root.previewHeight / client.height) : 0.2

			x: 2
			y: 2
			width: client ? Math.max(1, Math.round(client.width * k)) : 1
			height: client ? Math.max(1, Math.round(client.height * k)) : 1
			clip: true

			ScreencopyView {
				id: snapView
				captureSource: root.showPreview ? snapWindow.screen : null
				live: false
				x: snapper.client ? -(snapper.client.x - (snapWindow.output ? snapWindow.output.x : 0)) * snapper.k : 0
				y: snapper.client ? -(snapper.client.y - (snapWindow.output ? snapWindow.output.y : 0)) * snapper.k : 0
				width: snapWindow.screen.width * snapper.k
				height: snapWindow.screen.height * snapper.k
			}
		}
	}

	IpcHandler {
		target: "mangoSwitcher"

		function next(): string {
			root.step(1);
			return root.open ? "OPEN" : "EMPTY";
		}

		function prev(): string {
			root.step(-1);
			return root.open ? "OPEN" : "EMPTY";
		}

		function commit(): string {
			root.commit();
			return "OK";
		}

		function cancel(): string {
			root.cancel();
			return "OK";
		}
	}

	PanelWindow {
		id: overlay

		screen: Quickshell.screens.find(s => s.name === root.outputName) || Quickshell.screens[0]
		visible: root.shown || card.opacity > 0
		color: "transparent"

		WlrLayershell.namespace: "dms:mango-switcher"
		WlrLayershell.layer: WlrLayershell.Overlay
		WlrLayershell.exclusiveZone: -1
		WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

		anchors {
			left: true
			right: true
			top: true
			bottom: true
		}

		MouseArea {
			anchors.fill: parent
			enabled: root.open
			onClicked: root.cancel()
		}

		Item {
			id: keys
			anchors.fill: parent
			focus: root.shown

			Keys.onPressed: event => {
				if (event.key === Qt.Key_Escape) {
					root.cancel();
				} else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
					root.commit();
				} else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left || event.key === Qt.Key_H) {
					root.step(-1);
				} else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right || event.key === Qt.Key_L) {
					root.step(event.modifiers & Qt.ShiftModifier ? -1 : 1);
				} else {
					return;
				}
				event.accepted = true;
			}

			Keys.onReleased: event => {
				if (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr || event.key === Qt.Key_Meta || event.key === Qt.Key_Super_L) {
					root.commit();
					event.accepted = true;
				}
			}
		}

		Rectangle {
			id: card

			readonly property int columns: Math.max(1, Math.min(root.entries.length, root.showPreview ? 4 : 6))

			anchors.centerIn: parent
			width: grid.implicitWidth + Theme.spacingL * 2
			height: grid.implicitHeight + Theme.spacingL * 2
			radius: Theme.cornerRadiusL
			color: Theme.surfaceContainer
			border.width: 1
			border.color: Theme.outlineVariant
			opacity: root.shown ? 1 : 0
			scale: root.shown ? 1 : 0.98

			Behavior on opacity {
				enabled: root.animate
				NumberAnimation {
					duration: 90
					easing.type: Easing.OutCubic
				}
			}

			Behavior on scale {
				enabled: root.animate
				NumberAnimation {
					duration: 120
					easing.type: Theme.emphasizedEasing
				}
			}

			MouseArea {
				anchors.fill: parent
			}

			Grid {
				id: grid
				anchors.centerIn: parent
				columns: card.columns
				spacing: Theme.spacingS

				Repeater {
					model: root.entries

					Rectangle {
						id: item

						required property var modelData
						required property int index
						readonly property bool isSelected: root.selected === index
						readonly property string appId: modelData.appid || ""

						readonly property string snapshot: (root.snapshotGen, root.snapshots[modelData.id] ? root.snapshots[modelData.id].url : "")
						readonly property real aspect: (modelData.width > 0 && modelData.height > 0) ? modelData.width / modelData.height : 16 / 10

						width: root.showPreview ? root.previewWidth + Theme.spacingM * 2 : 148
						height: root.showPreview ? root.previewHeight + 72 : 132
						radius: Theme.cornerRadius
						color: isSelected ? Theme.secondaryContainer : (itemMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, Theme.stateLayerHover) : "transparent")

						Column {
							anchors.centerIn: parent
							width: parent.width - Theme.spacingM * 2
							spacing: Theme.spacingS

							Item {
								visible: root.showPreview
								anchors.horizontalCenter: parent.horizontalCenter
								width: root.previewWidth
								height: root.previewHeight

								ClippingRectangle {
									anchors.centerIn: parent
									width: item.aspect >= root.previewWidth / root.previewHeight ? parent.width : parent.height * item.aspect
									height: item.aspect >= root.previewWidth / root.previewHeight ? parent.width / item.aspect : parent.height
									radius: Theme.cornerRadiusS
									color: Theme.surfaceContainerHigh

									Image {
										anchors.fill: parent
										source: item.snapshot
										fillMode: Image.PreserveAspectCrop
										smooth: true
										visible: item.snapshot !== ""
									}

									IconImage {
										anchors.centerIn: parent
										visible: item.snapshot === ""
										width: 48
										height: 48
										source: item.appId ? Paths.getAppIcon(item.appId, DesktopEntries.heuristicLookup(item.appId)) : ""
										asynchronous: true
									}
								}
							}

							IconImage {
								anchors.horizontalCenter: parent.horizontalCenter
								width: root.showPreview ? 20 : 56
								height: width
								source: item.appId ? Paths.getAppIcon(item.appId, DesktopEntries.heuristicLookup(item.appId)) : ""
								asynchronous: true
							}

							StyledText {
								width: parent.width
								horizontalAlignment: Text.AlignHCenter
								elide: Text.ElideRight
								wrapMode: Text.NoWrap
								maximumLineCount: 1
								text: item.modelData.title || item.appId || "(Unnamed)"
								color: item.isSelected ? Theme.onSecondaryContainer : Theme.onSurface
								font.pixelSize: Theme.fontSizeSmall
								font.weight: item.isSelected ? Font.Medium : Font.Normal
							}

							StyledText {
								width: parent.width
								horizontalAlignment: Text.AlignHCenter
								visible: root.scope !== "tag"
								text: "Tag " + (item.modelData.tags || []).join(", ")
								color: Theme.onSurfaceVariant
								font.pixelSize: Theme.fontSizeSmall - 1
							}
						}

						MouseArea {
							id: itemMouse
							anchors.fill: parent
							hoverEnabled: true
							cursorShape: Qt.PointingHandCursor
							onClicked: {
								root.selected = item.index;
								root.commit();
							}
						}
					}
				}
			}
		}
	}
}
