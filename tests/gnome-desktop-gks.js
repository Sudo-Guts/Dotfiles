// GNOME 46 compositor test, run by gnome-desktop-gks.sh.
import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Scripting from 'resource:///org/gnome/shell/ui/scripting.js';

const work = GLib.getenv('GUTS_GKS_TEST_DIR');
const descendants = actor => [actor, ...actor.get_children().flatMap(descendants)];

function check(condition, message) {
    if (!condition)
        throw new Error(message);
}

async function waitFor(callback, message, attempts = 80) {
    for (let i = 0; i < attempts; i++) {
        const value = callback();
        if (value)
            return value;
        await Scripting.sleep(150);
    }
    throw new Error(message);
}

function send(device, keys) {
    for (const key of keys)
        device.notify_keyval(GLib.get_monotonic_time(), key, Clutter.KeyState.PRESSED);
    for (const key of [...keys].reverse())
        device.notify_keyval(GLib.get_monotonic_time(), key, Clutter.KeyState.RELEASED);
}

export async function run() {
    Main.overview.hide();
    await Scripting.sleep(900);
    const monitor = Main.layoutManager.primaryMonitor;
    const wm = global.workspace_manager;
    const area = wm.get_active_workspace().get_work_area_for_monitor(monitor.index);
    const actor = await waitFor(() => descendants(Main.uiGroup).find(widget =>
        widget.name === 'dashtodockContainer'), 'Ubuntu Dock is missing.');
    check(!actor.has_style_class_name('fixed'), 'The dock is still fixed.');
    const seat = Clutter.get_default_backend().get_default_seat();
    const pointer = seat.create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
    const center = monitor.x + monitor.width / 2;
    const bottom = monitor.y + monitor.height;
    const move = y => pointer.notify_absolute_motion(GLib.get_monotonic_time(), center, y);
    const hidden = () => actor._slider.slideX === 0;
    const shown = () => actor._slider.slideX === 1;
    async function exerciseDock() {
        move(monitor.y + monitor.height / 2);
        await waitFor(hidden, 'Dock did not hide after pointer left.');
        move(bottom - 1);
        await waitFor(shown, 'Dock did not reveal at the bottom edge.');
    }
    check(area.y + area.height === bottom, 'The hidden dock still reserves a bottom strut.');
    await exerciseDock();
    const background = descendants(actor).find(widget => widget.has_style_class_name?.('dash-background'));
    const node = background.get_theme_node();
    const color = node.get_background_color();
    const border = node.get_border_color(St.Side.BOTTOM);
    const [x, y] = background.get_transformed_position();
    const [width, height] = background.get_transformed_size();
    const gap = monitor.y + monitor.height - (y + height);
    print(`Dock: x=${x} y=${y} w=${width} h=${height} margen=${gap} área=${area.y}..${area.y + area.height}`);
    check(Math.abs(x + width / 2 - monitor.x - monitor.width / 2) < 2, 'Dock is not centered.');
    check(gap === 8, `Dock bottom margin is ${gap} px.`);
    if (actor.has_style_class_name("shrink"))
        check(height === 62, `Compact dock height differs from fixed reference: ${height} px.`);
    check([color.red, color.green, color.blue, color.alpha].join() === '17,17,27,255', 'Dock background differs.');
    check([border.red, border.green, border.blue].join() === '69,71,90' &&
        node.get_border_width(St.Side.BOTTOM) === 1 &&
        node.get_border_radius(St.Corner.BOTTOMLEFT) === 12, 'Dock border differs.');
    move(monitor.y + monitor.height / 2);
    await waitFor(hidden, 'Dock stayed visible on the desktop.');
    const before = new Set(global.get_window_actors());
    await Scripting.createTestWindow({width: 500, height: 300});
    await Scripting.waitTestWindows();
    const win = await waitFor(() => global.get_window_actors().find(a => !before.has(a))?.meta_window,
        'The test window was not created.');
    await waitFor(() => {
        const frame = win.get_frame_rect();
        return frame.y === area.y + 8 && frame.height === area.height - 16;
    }, 'Forge did not tile within the available area.');
    const geometry = () => {
        const rect = win.get_frame_rect();
        return [rect.x, rect.y, rect.width, rect.height].join(',');
    };
    const tiledGeometry = geometry();
    await exerciseDock();
    check(geometry() === tiledGeometry, 'Revealing the dock resized the tiled window.');
    move(monitor.y + monitor.height / 2);
    await waitFor(hidden, 'Dock stayed visible over a tiled window.');

    const keyboard = seat.create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
    const superKey = Clutter.KEY_Super_L;
    send(keyboard, [superKey, Clutter.KEY_2]);
    await waitFor(() => wm.get_active_workspace_index() === 1 && !Main.wm._switchInProgress,
        'Super+2 did not select workspace 2.');
    check(!wm.get_active_workspace().list_windows().includes(win), 'Workspace 2 should be empty.');
    send(keyboard, [superKey, Clutter.KEY_period]);
    await waitFor(() => wm.get_active_workspace_index() === 2 && !Main.wm._switchInProgress,
        'Super+period did not select the next empty workspace.');
    send(keyboard, [superKey, Clutter.KEY_comma]);
    await waitFor(() => wm.get_active_workspace_index() === 1 && !Main.wm._switchInProgress,
        'Super+comma did not select the previous empty workspace.');
    send(keyboard, [superKey, Clutter.KEY_comma]);
    await waitFor(() => wm.get_active_workspace_index() === 0 && !Main.wm._switchInProgress,
        'Super+comma did not select the previous workspace.');
    win.activate(global.get_current_time());
    await waitFor(() => global.display.focus_window === win, 'The test window did not receive focus.');
    send(keyboard, [superKey, Clutter.KEY_Shift_L, Clutter.KEY_2]);
    await waitFor(() => win.get_workspace()?.index() === 1 && !Main.wm._switchInProgress,
        'Super+Shift+2 did not move the window.');
    send(keyboard, [superKey, Clutter.KEY_2]);
    await waitFor(() => wm.get_active_workspace_index() === 1 && !Main.wm._switchInProgress,
        'The destination workspace did not open.');
    win.activate(global.get_current_time());
    await waitFor(() => global.display.focus_window === win, 'Could not refocus the moved window.');
    send(keyboard, [superKey, Clutter.KEY_m]);
    await waitFor(() => win.get_maximized() === 3, 'Super+M did not maximize.');
    const maximizedGeometry = geometry();
    await exerciseDock();
    check(geometry() === maximizedGeometry, 'Revealing the dock resized the maximized window.');
    move(monitor.y + monitor.height / 2);
    await waitFor(hidden, 'Dock stayed visible over a maximized window.');
    win.make_fullscreen();
    await waitFor(() => monitor.inFullscreen && win.is_fullscreen(), 'Window did not become fullscreen.');
    move(bottom - 1);
    await Scripting.sleep(1200);
    check(hidden(), 'The dock opened over a fullscreen window.');
    win.unmake_fullscreen();
    await waitFor(() => !monitor.inFullscreen && !win.is_fullscreen(), 'Window did not exit fullscreen.');
    move(monitor.y + monitor.height / 2);

    // Linux evdev codes for Super, BackSpace (physical Delete) and Delete (Supr).
    const superWithKeycode = code => {
        for (const [keycode, state] of [[125, Clutter.KeyState.PRESSED], [code, Clutter.KeyState.PRESSED],
            [code, Clutter.KeyState.RELEASED], [125, Clutter.KeyState.RELEASED]])
            keyboard.notify_key(GLib.get_monotonic_time(), keycode, state);
    };
    const hasWindow = () => global.get_window_actors().some(actor => actor.meta_window === win);
    await waitFor(() => global.display.focus_window === win, 'The close test window lost focus.');
    superWithKeycode(111);
    await Scripting.sleep(500);
    check(hasWindow(), 'Super+Supr should leave the test window open.');
    superWithKeycode(14);
    await waitFor(() => !hasWindow(), 'Super+BackSpace did not close the test window.');
    print('Dock: autoocultamiento y activación por borde verificados con ventanas acopladas, maximizadas y a pantalla completa.');
    print('GKS: Super+coma/punto en espacios vacíos, Super+2, Super+Mayús+2, Super+M y Super+Delete física probados en Wayland. Super+Supr dejó la ventana abierta.');
    GLib.file_set_contents(`${work}/gks-tested`, 'ok');
    await waitFor(() => GLib.file_test(`${work}/gks-reverted`, GLib.FileTest.EXISTS),
        'Reversal did not finish.', 180);
}
