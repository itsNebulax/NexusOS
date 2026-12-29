# NexusOS widgets (plugin format 1)

A widget is one JSON file, at most 4 KB. Import it in Nexus Hub, Widgets, Import widget.

```json
{ "nexusWidget": 1, "name": "Week number", "type": "clock", "format": "week" }
```

| Field | Rule |
|---|---|
| name | 1-24 letters, digits or spaces |
| type | text, clock, cpu, memory, network, shortcut |
| text | text widgets only, 120 characters; `[ ] # % " '` are removed |
| format | clock only: time, seconds, date, week |
| target | shortcut only: the app id of an app installed on this PC |

Permissions: none to grant. A widget cannot run code, read files or use the network.
For more than this, write a Rainmeter skin yourself. Skins can run programs, so only use ones you trust.

# Plugins (`.nexusplugin`)

One JSON file, at most 32 KB: up to 8 widgets and at most one theme. Example: `docs/examples/starter.nexusplugin`.
Install, enable/disable and remove in Nexus Hub, Plugins. Fields: `nexusPlugin` (1), `name`, `version`,
`description`, `widgets`, `theme`. A plugin cannot run code or change shortcuts, and never overwrites your widgets or themes.

# Themes (`.nexustheme`)

```json
{ "nexusTheme": 1, "accent": "96,200,250", "background": "13,12,19", "text": "236,234,244", "opacity": 225, "font": "Segoe UI", "gap": 10 }
```
