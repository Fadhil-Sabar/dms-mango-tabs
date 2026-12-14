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

	property var mru: []
	property bool open: false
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
			return;
		}
		if (entries.length === 0)
			return;
		selected = (selected + delta + entries.length) % entries.length;
	}

	function commit() {
		if (!open)
			return;
		const w = entries[selected];
		open = false;
		if (w)
			MangoService.dispatch("focusid client," + w.id);
	}

	function cancel() {
		open = false;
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
		visible: root.open || card.opacity > 0
		color: "transparent"

		WlrLayershell.namespace: "dms:mango-switcher"
		WlrLayershell.layer: WlrLayershell.Overlay
		WlrLayershell.exclusiveZone: -1
		WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
			focus: root.open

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

			readonly property int columns: Math.max(1, Math.min(root.entries.length, 6))

			anchors.centerIn: parent
			width: grid.implicitWidth + Theme.spacingL * 2
			height: grid.implicitHeight + Theme.spacingL * 2
			radius: Theme.cornerRadiusL
			color: Theme.surfaceContainer
			border.width: 1
			border.color: Theme.outlineVariant
			opacity: root.open ? 1 : 0
			scale: root.open ? 1 : 0.96

			Behavior on opacity {
				enabled: root.animate
				NumberAnimation {
					duration: Theme.expressiveDurations.expressiveFastEffects
					easing.type: Easing.BezierSpline
					easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
				}
			}

			Behavior on scale {
				enabled: root.animate
				NumberAnimation {
					duration: Theme.expressiveDurations.expressiveFastSpatial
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

						width: 148
						height: 132
						radius: Theme.cornerRadius
						color: isSelected ? Theme.secondaryContainer : (itemMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, Theme.stateLayerHover) : "transparent")

						Behavior on color {
							enabled: root.animate
							ColorAnimation {
								duration: Theme.expressiveDurations.expressiveFastEffects
								easing.type: Easing.BezierSpline
								easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
							}
						}

						Column {
							anchors.centerIn: parent
							width: parent.width - Theme.spacingM * 2
							spacing: Theme.spacingS

							IconImage {
								anchors.horizontalCenter: parent.horizontalCenter
								width: 56
								height: 56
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
