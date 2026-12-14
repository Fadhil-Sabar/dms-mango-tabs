import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
	id: root

	layerNamespacePlugin: "mango-tabs"

	readonly property string titleMode: pluginData.titleMode ?? "focused"
	readonly property int maxTitleWidth: pluginData.maxTitleWidth ?? 240
	readonly property bool monocleOnly: pluginData.monocleOnly ?? false
	readonly property bool includeFloating: pluginData.includeFloating ?? false
	readonly property bool middleClickClose: pluginData.middleClickClose ?? true
	readonly property bool scrollToCycle: pluginData.scrollToCycle ?? true
	readonly property bool animate: (pluginData.animations ?? true) && !SettingsData.reduceMotion

	readonly property bool isMonocle: {
		const out = MangoService.outputs[screenName];
		const tag = out && out.tags ? out.tags.find(t => t.focused) : null;
		return !!tag && tag.layout === "M";
	}

	_visibilityOverride: monocleOnly
	_visibilityOverrideValue: isMonocle

	readonly property string screenName: parentScreen ? parentScreen.name : ""
	readonly property var activeTags: {
		const out = MangoService.outputs[screenName];
		if (!out || !out.tags)
			return [];
		return out.tags.filter(t => t.focused).map(t => t.tag + 1);
	}
	readonly property var tabs: {
		if (!CompositorService.isMango || !screenName)
			return [];
		return (MangoService.windows || []).filter(c => c.monitor === screenName && (root.includeFloating || !c.is_floating) && !c.is_minimized && !c.is_scratchpad && !c.is_namedscratchpad && (c.tags || []).some(t => root.activeTags.includes(t)));
	}

	readonly property var clientMap: {
		const map = {};
		for (const c of tabs)
			map[c.id] = c;
		return map;
	}

	ListModel {
		id: tabModel
	}

	function syncModel() {
		const ids = tabs.map(c => c.id);
		for (let i = tabModel.count - 1; i >= 0; i--) {
			if (!ids.includes(tabModel.get(i).cid))
				tabModel.remove(i);
		}
		for (let i = 0; i < ids.length; i++) {
			let found = -1;
			for (let j = i; j < tabModel.count; j++) {
				if (tabModel.get(j).cid === ids[i]) {
					found = j;
					break;
				}
			}
			if (found === -1)
				tabModel.insert(i, { "cid": ids[i] });
			else if (found !== i)
				tabModel.move(found, i, 1);
		}
	}

	onTabsChanged: {
		syncModel();
		if (expectedOrder !== null && tabs.map(c => c.id).join(",") === expectedOrder)
			resetDrag();
	}
	Component.onCompleted: syncModel()

	function focusClient(id) {
		MangoService.dispatch("focusid client," + id);
	}

	function closeClient(id) {
		MangoService.dispatch("killclient client," + id);
	}

	property int dragIndex: -1
	property int dropIndex: -1
	property real dragDelta: 0
	property real dragWidth: 0
	property bool settling: false
	property var expectedOrder: null

	function moveClient(cid, steps) {
		const dir = steps > 0 ? "next" : "prev";
		for (let i = 0; i < Math.abs(steps); i++)
			MangoService.dispatch("exchange_stack_client," + dir + " client," + cid);
	}

	function resetDrag() {
		settling = true;
		dragIndex = -1;
		dropIndex = -1;
		dragDelta = 0;
		dragWidth = 0;
		expectedOrder = null;
		settleTimer.stop();
		Qt.callLater(() => root.settling = false);
	}

	function finishDrag(cid) {
		const steps = dropIndex - dragIndex;
		if (steps === 0) {
			resetDrag();
			return;
		}
		const ids = tabs.map(c => c.id);
		const moved = ids.splice(dragIndex, 1)[0];
		ids.splice(dropIndex, 0, moved);
		expectedOrder = ids.join(",");
		moveClient(cid, steps);
		settleTimer.restart();
	}

	Timer {
		id: settleTimer
		interval: 600
		onTriggered: root.resetDrag()
	}

	function cycle(delta) {
		MangoService.dispatch(delta > 0 ? "focusstack,next" : "focusstack,prev");
	}

	horizontalBarPill: Component {
		Row {
			spacing: Theme.spacingXS

			StyledText {
				visible: tabModel.count === 0
				anchors.verticalCenter: parent.verticalCenter
				text: "—"
				color: Theme.onSurfaceVariant
				font.pixelSize: Theme.fontSizeSmall
			}

			Repeater {
				id: tabRepeater
				model: tabModel

				Rectangle {
					id: tab

					required property int cid
					required property int index
					readonly property bool dragged: root.dragIndex === index
					readonly property real shiftX: {
						if (root.dragIndex < 0)
							return 0;
						if (dragged)
							return root.dragDelta;
						const gap = root.dragWidth + Theme.spacingXS;
						if (root.dragIndex < root.dropIndex && index > root.dragIndex && index <= root.dropIndex)
							return -gap;
						if (root.dragIndex > root.dropIndex && index >= root.dropIndex && index < root.dragIndex)
							return gap;
						return 0;
					}

					z: dragged ? 1 : 0
					transform: Translate {
						x: tab.shiftX

						Behavior on x {
							enabled: root.animate && !tab.dragged && !root.settling
							NumberAnimation {
								duration: Theme.expressiveDurations.expressiveFastSpatial
								easing.type: Theme.emphasizedEasing
							}
						}
					}
					readonly property var client: root.clientMap[cid] || ({})
					readonly property bool focused: client.is_focused === true
					readonly property string appId: client.appid || ""

					anchors.verticalCenter: parent.verticalCenter
					height: Math.round(root.widgetThickness * 0.8)
					width: tabRow.implicitWidth + Theme.spacingS * 2
					radius: Theme.cornerRadiusS
					color: focused ? Theme.secondaryContainer : (tabMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, Theme.stateLayerHover) : "transparent")
					opacity: 0
					scale: 0.85
					Component.onCompleted: appear.start()

					Behavior on color {
						enabled: root.animate
						ColorAnimation {
							duration: Theme.expressiveDurations.expressiveFastEffects
							easing.type: Easing.BezierSpline
							easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
						}
					}

					ParallelAnimation {
						id: appear
						NumberAnimation {
							target: tab
							property: "opacity"
							to: 1
							duration: !root.animate ? 0 : Theme.expressiveDurations.expressiveFastEffects
						}
						NumberAnimation {
							target: tab
							property: "scale"
							to: 1
							duration: !root.animate ? 0 : Theme.expressiveDurations.expressiveFastSpatial
							easing.type: Theme.emphasizedEasing
						}
					}

					Row {
						id: tabRow
						anchors.centerIn: parent
						spacing: Theme.spacingXS

						IconImage {
							anchors.verticalCenter: parent.verticalCenter
							width: root.iconSize
							height: root.iconSize
							source: tab.appId ? Paths.getAppIcon(tab.appId, DesktopEntries.heuristicLookup(tab.appId)) : ""
							asynchronous: true
							visible: status === Image.Ready
						}

						Item {
							id: titleBox
							readonly property bool shown: root.titleMode === "all" || (root.titleMode === "focused" && tab.focused)
							readonly property real fullWidth: Math.min(Math.ceil(titleMetrics.advanceWidth) + 1, root.maxTitleWidth)
							anchors.verticalCenter: parent.verticalCenter
							visible: width > 0.5
							width: shown ? fullWidth : 0
							height: titleText.implicitHeight
							opacity: shown ? 1 : 0
							clip: true

							Behavior on width {
								enabled: root.animate
								NumberAnimation {
									duration: Theme.expressiveDurations.expressiveFastSpatial
									easing.type: Theme.emphasizedEasing
								}
							}

							Behavior on opacity {
								enabled: root.animate
								NumberAnimation {
									duration: Theme.expressiveDurations.expressiveFastEffects
									easing.type: Easing.BezierSpline
									easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
								}
							}

							TextMetrics {
								id: titleMetrics
								font: titleText.font
								text: titleText.text
							}

							StyledText {
								id: titleText
								width: titleBox.fullWidth
								elide: Text.ElideRight
								wrapMode: Text.NoWrap
								maximumLineCount: 1
								text: tab.client.title || tab.appId || "(Unnamed)"
								color: tab.focused ? Theme.onSecondaryContainer : Theme.onSurfaceVariant
								font.pixelSize: Theme.fontSizeSmall
								font.weight: tab.focused ? Font.Medium : Font.Normal
							}
						}
					}

					MouseArea {
						id: tabMouse

						property real pressX: 0
						property bool dragging: false

						function sceneX(mouse) {
							return mapToItem(null, mouse.x, mouse.y).x;
						}

						function dropFor(delta) {
							const center = tab.x + tab.width / 2 + delta;
							let drop = 0;
							for (let i = 0; i < tabRepeater.count; i++) {
								const item = tabRepeater.itemAt(i);
								if (!item || i === tab.index)
									continue;
								if (item.x + item.width / 2 < center)
									drop++;
							}
							return drop;
						}

						anchors.fill: parent
						hoverEnabled: true
						cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
						acceptedButtons: Qt.LeftButton | Qt.MiddleButton
						preventStealing: true

						onPressed: mouse => {
							if (mouse.button !== Qt.LeftButton || root.expectedOrder !== null)
								return;
							pressX = sceneX(mouse);
							dragging = false;
						}

						onPositionChanged: mouse => {
							if (!(mouse.buttons & Qt.LeftButton) || root.expectedOrder !== null)
								return;
							const delta = sceneX(mouse) - pressX;
							if (!dragging && Math.abs(delta) > 6) {
								dragging = true;
								root.dragWidth = tab.width;
								root.dragIndex = tab.index;
							}
							if (dragging) {
								root.dragDelta = delta;
								root.dropIndex = dropFor(delta);
							}
						}

						onReleased: mouse => {
							if (mouse.button === Qt.MiddleButton) {
								if (root.middleClickClose)
									root.closeClient(tab.cid);
								return;
							}
							if (mouse.button !== Qt.LeftButton)
								return;
							if (dragging) {
								dragging = false;
								root.finishDrag(tab.cid);
							} else if (root.expectedOrder === null) {
								root.focusClient(tab.cid);
							}
						}

						onCanceled: {
							if (dragging) {
								dragging = false;
								root.resetDrag();
							}
						}

						onWheel: wheel => {
							if (root.scrollToCycle)
								root.cycle(wheel.angleDelta.y < 0 ? 1 : -1);
						}
					}
				}
			}
		}
	}
}
