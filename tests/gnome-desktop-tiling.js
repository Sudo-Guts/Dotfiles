// GNOME Shell's automation module runs this only in the disposable test compositor.
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Scripting from 'resource:///org/gnome/shell/ui/scripting.js';

const work = GLib.getenv('GUTS_TILING_TEST_DIR');
const windows = () => global.get_window_actors().map(actor => actor.meta_window);
const frame = window => window.get_frame_rect();
const geometry = r => [r.x, r.y, r.width, r.height];

function check(condition, message) {
    if (!condition)
        throw new Error(message);
}

async function waitFor(predicate, message, attempts = 80) {
    for (let attempt = 0; attempt < attempts; attempt++) {
        const result = predicate();
        if (result)
            return result;
        await Scripting.sleep(150);
    }
    throw new Error(typeof message === "function" ? message() : message);
}

function launch(command, variable, backend) {
    const launcher = new Gio.SubprocessLauncher({flags: Gio.SubprocessFlags.NONE});
    if (variable)
        launcher.setenv(variable, backend, true);
    return launcher.spawnv(command);
}

async function focus(window) {
    window.activate(global.get_current_time());
    await waitFor(() => global.display.focus_window === window, `Could not focus ${window.title}.`);
    await Scripting.sleep(250);
}

function shortcut(keyboard, keys) {
    for (const key of keys)
        keyboard.notify_keyval(GLib.get_monotonic_time(), key, Clutter.KeyState.PRESSED);
    for (const key of [...keys].reverse())
        keyboard.notify_keyval(GLib.get_monotonic_time(), key, Clutter.KeyState.RELEASED);
}

async function sampleWindow(forge) {
    const prior = new Set(windows());
    await Scripting.createTestWindow({width: 500, height: 300});
    await Scripting.waitTestWindows();
    return waitFor(() => windows().find(window => !prior.has(window) && forge.findNodeWindow(window)),
        'Forge did not track the test window.');
}

export async function run() {
    const uuid = 'forge@jmmaranan.com';
    const forge = await waitFor(() => Main.extensionManager.lookup(uuid)?.stateObj?.extWm,
        'Forge did not initialize.');
    await waitFor(() => Main.panel.has_style_class_name('openbar'), 'The floating panel is missing.');
    Main.overview.hide();
    const seat = Clutter.get_default_backend().get_default_seat();
    const pointer = seat.create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
    pointer.notify_absolute_motion(GLib.get_monotonic_time(), 600, 340);
    await Scripting.sleep(500);

    const first = await sampleWindow(forge);
    const area = first.get_work_area_current_monitor();
    const panelBottom = Main.panel.get_transformed_position()[1] + Main.panel.get_transformed_size()[1];
    check(area.y >= panelBottom, 'Work area overlaps Open Bar.');
    const fillsArea = window => {
        const rect = frame(window);
        return rect.x === area.x + 8 && rect.y === area.y + 8 &&
            rect.width === area.width - 16 && rect.height === area.height - 16;
    };
    await waitFor(() => fillsArea(first),
        () => `Single window ${geometry(frame(first))} does not fill the area ${geometry(area)} with 8 px margins.`);
    print(`Área de trabajo: ${geometry(area)}; panel hasta y=${panelBottom}`);

    const second = await sampleWindow(forge);
    const [left, right] = await waitFor(() => {
        const ordered = [first, second].sort((a, b) => frame(a).x - frame(b).x);
        const [l, r] = ordered.map(frame);
        return l.x === area.x + 8 && l.y === area.y + 8 && r.y === l.y &&
            r.x - (l.x + l.width) === 8 && r.x + r.width === area.x + area.width - 8
            ? ordered : null;
    }, () => `Two windows did not tile with 8 px gaps: ${geometry(frame(first))} and ${geometry(frame(second))}.`);

    const keyboard = seat.create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
    const mods = [Clutter.KEY_Super_L, Clutter.KEY_Alt_L];
    await focus(right);
    await waitFor(() => right.get_compositor_private()?.border?.visible, 'The focus border is missing.');
    const style = right.get_compositor_private().border.get_theme_node();
    const border = style.get_border_color(St.Side.TOP);
    check(style.get_border_width(St.Side.TOP) === 2 &&
        [border.red, border.green, border.blue].join() === '203,166,247', 'Wrong focus border.');
    shortcut(keyboard, [...mods, Clutter.KEY_h]);
    await waitFor(() => global.display.focus_window === left, 'Directional shortcut did not move focus.');
    const priorWidth = frame(left).width;
    shortcut(keyboard, [...mods, Clutter.KEY_Control_L, Clutter.KEY_l]);
    await waitFor(() => frame(left).width !== priorWidth &&
        frame(right).x - (frame(left).x + frame(left).width) === 8, 'Resize did not preserve the gap.');

    await focus(first);
    shortcut(keyboard, [...mods, Clutter.KEY_f]);
    await waitFor(() => forge.findNodeWindow(first)?.isFloat() && fillsArea(second),
        () => `Floating did not free the slot: first=${geometry(frame(first))}, mode=${forge.findNodeWindow(first)?.mode}, second=${geometry(frame(second))}.`);
    shortcut(keyboard, [...mods, Clutter.KEY_f]);
    await waitFor(() => !forge.findNodeWindow(first)?.isFloat() && !fillsArea(second),
        'Window did not return to tiling.');

    second.make_fullscreen();
    await waitFor(() => second.is_fullscreen() && !Main.layoutManager.panelBox.visible,
        'Fullscreen did not hide the panel.');
    second.unmake_fullscreen();
    await waitFor(() => !second.is_fullscreen() && Main.layoutManager.panelBox.visible &&
        frame(second).y >= panelBottom, 'Window did not respect the panel after fullscreen.');

    const wm = global.workspace_manager;
    check(wm.get_n_workspaces() === 4, 'The workspace count changed.');
    const other = wm.get_workspace_by_index(1);
    second.change_workspace(other);
    other.activate(global.get_current_time());
    await waitFor(() => !Main.wm._switchInProgress, 'Workspace animation did not finish.');
    await waitFor(() => wm.get_active_workspace_index() === 1 && fillsArea(second),
        'Forge did not arrange the second workspace.');
    wm.get_workspace_by_index(0).activate(global.get_current_time());
    await waitFor(() => !Main.wm._switchInProgress, 'Return animation did not finish.');
    await waitFor(() => fillsArea(first), 'First workspace did not expand its remaining window.');
    second.change_workspace(wm.get_workspace_by_index(0));
    await waitFor(() => !fillsArea(first), 'Forge did not arrange the returned window.');
    second.delete(global.get_current_time());
    await waitFor(() => !windows().includes(second) && fillsArea(first), 'Closing did not expand the remaining tile.');
    first.delete(global.get_current_time());
    await waitFor(() => !windows().includes(first), 'The last test window did not close.');
    print('B4.1: apertura, redistribución, foco, flotación, redimensionamiento, pantalla completa y espacios verificados.');

    let gtkWave;
    let dialogApp;
    try {
        gtkWave = launch(['/usr/bin/gtkwave', `${work}/sample.vcd`], 'GDK_BACKEND', 'wayland');
        const wave = await waitFor(() => windows().find(window =>
            /gtkwave|sample\.vcd/i.test(window.get_title() ?? '') &&
            forge.findNodeWindow(window)?.isTile() && frame(window).y >= area.y + 8),
        'GTKWave did not settle below the work area margin.');
        check(wave.get_client_type() === Meta.WindowClientType.WAYLAND, 'GTKWave is not native Wayland.');
        print(`Wayland GTKWave: ${wave.get_title()}`);

        dialogApp = launch(['/usr/bin/gjs', '-m', `${work}/dialog.js`]);
        const dialog = await waitFor(() => windows().find(window => window.get_title() === 'GUTS B4.1 Dialog'),
            'The transient test dialog did not open.');
        await waitFor(() => {
            const node = forge.findNodeWindow(dialog);
            return dialog.get_transient_for() && forge.isFloatingExempt(dialog) &&
                (!node || node.isFloat()) && frame(dialog).width < area.width / 2;
        }, () => `Dialog frame=${geometry(frame(dialog))}, mode=${forge.findNodeWindow(dialog)?.mode},
            transient=${Boolean(dialog.get_transient_for())}, exempt=${forge.isFloatingExempt(dialog)}`);
        print('B4.1: diálogo transitorio flotante.');
    } finally {
        gtkWave?.force_exit();
        dialogApp?.force_exit();
    }

    GLib.file_set_contents(`${work}/tiling-tested`, 'ok');
    await waitFor(() => GLib.file_test(`${work}/tiling-reverted`, GLib.FileTest.EXISTS),
        'The command did not finish reversing B4.1.', 160);
    check(!Main.extensionManager.lookup(uuid) && Main.panel.has_style_class_name('openbar'),
        'Reversal left Forge loaded or removed the panel.');
    print('B4.1: reversión visual y panel conservado.');
}
