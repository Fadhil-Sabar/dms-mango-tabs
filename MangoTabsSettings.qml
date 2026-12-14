import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
	id: root
	pluginId: "mangoTabs"

	SelectionSetting {
		settingKey: "titleMode"
		label: "Window titles"
		description: "Which tabs show their window title"
		options: [
			{
				"label": "Focused window only",
				"value": "focused"
			},
			{
				"label": "All windows",
				"value": "all"
			},
			{
				"label": "Icons only",
				"value": "none"
			}
		]
		defaultValue: "focused"
	}

	SliderSetting {
		settingKey: "maxTitleWidth"
		label: "Max title width"
		description: "Longer titles are elided"
		minimum: 60
		maximum: 480
		defaultValue: 240
		unit: "px"
	}

	ToggleSetting {
		settingKey: "monocleOnly"
		label: "Only in monocle layout"
		description: "Hide the widget when the active tag uses another layout"
		defaultValue: false
	}

	ToggleSetting {
		settingKey: "includeFloating"
		label: "Include floating windows"
		defaultValue: false
	}

	ToggleSetting {
		settingKey: "middleClickClose"
		label: "Middle click closes window"
		defaultValue: true
	}

	ToggleSetting {
		settingKey: "scrollToCycle"
		label: "Scroll to cycle focus"
		defaultValue: true
	}

	SelectionSetting {
		settingKey: "switcherScope"
		label: "Alt+Tab switcher scope"
		description: "Windows listed by the switcher (dms ipc call mangoSwitcher next)"
		options: [
			{
				"label": "All windows",
				"value": "all"
			},
			{
				"label": "Current monitor",
				"value": "monitor"
			},
			{
				"label": "Current tag",
				"value": "tag"
			}
		]
		defaultValue: "all"
	}

	ToggleSetting {
		settingKey: "switcherPreview"
		label: "Alt+Tab window previews"
		description: "Thumbnail of each window, taken after it stays focused and visible for a second. Kept in memory only"
		defaultValue: true
	}

	ToggleSetting {
		settingKey: "animations"
		label: "Animations"
		description: "Also disabled when DMS reduce motion is on"
		defaultValue: true
	}
}
