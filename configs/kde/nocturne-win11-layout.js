// nocturne-win11-layout.js — Plasma 6 panel layout, Windows 11 style.
// Loaded by: qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript
// A bottom full-width panel: Start (left), centered icons, tray + clock (right).
// Remove all panels first so the script is safe to run again.

panels().forEach(function (p) { p.remove(); });

var panel = new Panel();
panel.location = "bottom";
panel.height = Math.round(gridUnit * 2.6);

try { panel.alignment = "center"; } catch (e) {}

var start = panel.addWidget("org.kde.plasma.kickoff");
try {
    start.currentConfigGroup = ["General"];
    start.writeConfig("icon", "start-here-kde");
    start.writeConfig("useCustomButtonImage", "false");
} catch (e) {}

var tasks = panel.addWidget("org.kde.plasma.icontasks");
try {
    tasks.currentConfigGroup = ["General"];
    tasks.writeConfig("launchers", [
        "applications:org.kde.dolphin.desktop",
        "applications:firefox.desktop",
        "applications:org.kde.konsole.desktop",
        "applications:org.kde.kate.desktop"
    ].join(","));
    tasks.writeConfig("showOnlyCurrentScreen", "true");
} catch (e) {}

var pager = panel.addWidget("org.kde.plasma.pager");
try {
    pager.currentConfigGroup = ["General"];
    pager.writeConfig("displayedText", "0");
} catch (e) {}

try { panel.addWidget("org.kde.plasma.marginsseparator"); } catch (e) {}

var tray = panel.addWidget("org.kde.plasma.systemtray");
try {
    tray.currentConfigGroup = ["General"];
    tray.writeConfig("scaleIconsToFit", "true");
} catch (e) {}

var clock = panel.addWidget("org.kde.plasma.digitalclock");
try {
    clock.currentConfigGroup = ["Appearance"];
    clock.writeConfig("showSeconds", "Never");
    clock.writeConfig("dateFormat", "custom");
    clock.writeConfig("customDateFormat", "dd/MM/yyyy");
} catch (e) {}

try { panel.addWidget("org.kde.plasma.showdesktop"); } catch (e) {}

// Rounded panel look needs the widget style; keep a small margin like Windows 11.
try { panel.floating = true; } catch (e) {}

print("nocturne: Windows 11 panel layout applied");
