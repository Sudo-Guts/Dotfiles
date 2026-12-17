// GNOME Shell automation script for the disposable Wayland test session.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import Shell from 'gi://Shell';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Scripting from 'resource:///org/gnome/shell/ui/scripting.js';

const directory = GLib.getenv('GUTS_PANEL_TEST_DIR');
const assistant = 'file:///usr/share/gnome-shell/extensions/tiling-assistant@ubuntu.com/src/extension';

function check(condition, message) {
    if (!condition)
        throw new Error(message);
}

async function waitFor(predicate, message) {
    for (let attempt = 0; attempt < 160; attempt++) {
        if (predicate())
            return;
        await Scripting.sleep(200);
    }
    throw new Error(message);
}

function descendants(actor) {
    return [actor, ...actor.get_children().flatMap(descendants)];
}

function frame(rect) {
    return [rect.x, rect.y, rect.width, rect.height];
}

function color(value) {
    return [value.red, value.green, value.blue, value.alpha].join(',');
}

async function screenshot(filename) {
    const file = Gio.File.new_for_path(`${directory}/${filename}`);
    const stream = file.replace(null, false, Gio.FileCreateFlags.PRIVATE, null);
    try {
        await new Shell.Screenshot().screenshot(false, stream);
    } finally {
        stream.close(null);
    }
}

export async function run() {
    const panel = Main.panel;
    await waitFor(() => color(panel.get_theme_node().get_background_color()) === '17,17,27,255',
        'Open Bar did not render the opaque panel.');
    Main.overview.hide();
    await Scripting.sleep(500);

    const monitor = Main.layoutManager.primaryMonitor;
    const [x, y] = panel.get_transformed_position();
    const [width, height] = panel.get_transformed_size();
    const node = panel.get_theme_node();
    print(`Panel x=${x} y=${y} width=${width} height=${height}`);
    check(x === monitor.x + 8 && y === monitor.y + 8 && width === monitor.width - 16,
        'Panel margins are not 8 px.');
    check(height === 36, `Panel height is ${height} px, expected 36.`);
    check(node.get_border_width(St.Side.TOP) === 1 &&
        color(node.get_border_color(St.Side.TOP)) === '69,71,90,255' &&
        node.get_border_radius(St.Corner.TOPLEFT) === 12, 'Panel border differs.');
    check(color(node.get_foreground_color()) === '205,214,244,255', 'Panel text color differs.');
    const labels = descendants(panel).filter(actor => actor.has_style_class_name?.('space-bar-workspace-label'));
    check(labels.map(label => label.get_text()).join(',') === 'DEV,EDA,DOC,MISC', 'Workspace labels differ.');
    const active = labels.find(label => label.has_style_class_name('active'));
    check(active && color(active.get_theme_node().get_background_color()) === '203,166,247,255',
        'The active workspace does not have the accent color.');
    const {vitalsMenu, dateMenu, quickSettings, activities} = panel.statusArea;
    check(vitalsMenu && dateMenu && quickSettings && activities.visible, 'A panel indicator is missing.');
    check(panel._centerBox.contains(dateMenu.container) && panel._rightBox.contains(vitalsMenu.container),
        'The clock or Vitals moved to a different panel section.');
    dateMenu.menu.open();
    check(dateMenu.menu.isOpen && dateMenu._calendar, 'The calendar did not open.');
    dateMenu.menu.close();
    await waitFor(() => ['_processor_usage_', '_memory_usage_', '_temperature_processor_0_']
        .every(key => /[0-9]/.test(vitalsMenu._hotLabels[key]?.get_text() ?? '')),
    'Vitals did not render its three sensor values.');


    const windows = () => global.display.get_tab_list(Meta.TabList.NORMAL_ALL, null);
    const priorWindows = new Set(windows());
    await Scripting.createTestWindow({width: 620, height: 360});
    await Scripting.waitTestWindows();
    const window = windows().find(candidate => !priorWindows.has(candidate));
    check(window, 'Cannot locate the GNOME test window.');
    const area = window.get_work_area_current_monitor();
    check(area.y >= y + height, 'Work area overlaps the panel.');
    window.maximize(Meta.MaximizeFlags.BOTH);
    await waitFor(() => frame(window.get_frame_rect()).join() === frame(area).join(),
        'Maximized window does not fill the work area.');
    print(`Maximized: ${frame(window.get_frame_rect())}`);
    await screenshot('maximized.png');

    const {TilingWindowManager} = await import(`${assistant}/tilingWindowManager.js`);
    const {Rect} = await import(`${assistant}/utility.js`);
    await TilingWindowManager.tile(window, new Rect({
        x: area.x, y: area.y, width: Math.floor(area.width / 2), height: area.height,
    }), {openTilingPopup: false, skipAnim: true});
    await waitFor(() => {
        const rect = window.get_frame_rect();
        return rect.x === area.x + 8 && rect.y === area.y + 8 &&
            rect.width < area.width / 2 && rect.y + rect.height <= area.y + area.height - 8;
    }, 'Tiled window does not fit the work area.');
    const tiled = window.get_frame_rect();
    print(`Tiled: ${frame(tiled)}; work area: ${frame(area)}`);
    await screenshot('tiled.png');

    GLib.file_set_contents(`${directory}/panel-tested`, 'ok');
    await waitFor(() => GLib.file_test(`${directory}/panel-reverted`, GLib.FileTest.EXISTS),
        'The command did not finish reversing B3.3.');
    check(!panel.has_style_class_name('openbar') && activities.visible && vitalsMenu.visible,
        'Reversal did not restore the panel or preserve its indicators.');
    print('B3.3: visual geometry, panel indicators, maximization, tiling and visual reversal verified.');
}
