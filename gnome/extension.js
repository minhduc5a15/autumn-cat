import GLib from 'gi://GLib';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

export default class AutumnCat extends Extension {
    enable() {
        this._source = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 40, () => {
            try {
                this._update();
            } catch (error) {
                console.error(error);
                this._clear();
                this._source = 0;
                return GLib.SOURCE_REMOVE;
            }
            return GLib.SOURCE_CONTINUE;
        });
    }

    _update() {
        const now = GLib.get_monotonic_time();
        if (!this._window) {
            if (now < (this._searchAfter ?? 0))
                return;
            this._searchAfter = now + 500000;
            const win = global.get_window_actors().map(a => a.get_meta_window())
                .find(w => w && /^Autumn Cat #[1-9][0-9]{0,8}( \(DEBUG\))?$/.test(w.get_title() ?? ''));
            if (!win)
                return;
            this._window = win;
            this._closed = win.connect('unmanaged', () => this._clear());
            this._file = GLib.build_filenamev([GLib.get_user_runtime_dir(),
                'autumn-cat-' + win.get_title().match(/#([0-9]+)/)[1]]);
            const area = win.get_work_area_current_monitor();
            const rect = win.get_frame_rect();
            win.make_above();
            win.move_frame(true, area.x + area.width - rect.width - 22,
                area.y + area.height - rect.height - 22);
        }

        const rect = this._window.get_frame_rect();
        const [x, y] = global.get_pointer();
        const unit = Math.max(1, rect.width * 1.18);
        const direction = v => (Math.atan(v / unit) / (Math.PI / 2)).toFixed(3);
        const sample = direction(x - rect.x - rect.width / 2) + ' ' +
            direction(y - rect.y - rect.height * 0.48);
        if (sample !== this._last || now - this._sent > 250000) {
            GLib.file_set_contents(this._file, now + ' ' + sample);
            this._last = sample;
            this._sent = now;
        }
    }

    _clear() {
        if (this._closed)
            this._window.disconnect(this._closed);
        if (this._file)
            GLib.unlink(this._file);
        this._closed = this._file = this._window = this._last = null;
    }

    disable() {
        if (this._source)
            GLib.Source.remove(this._source);
        if (this._window)
            this._window.unmake_above();
        this._clear();
    }
}
