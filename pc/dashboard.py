"""RV-Beat live dashboard | Group 3 S19, Shahzaib Ahmed.

python pc/dashboard.py --port fake --source sweep
python pc/dashboard.py --port iss --speed 0 --save result.png --export session
See docs/S19_DASHBOARD.md for controls, provenance and the temporary S18 adapter.
"""
from __future__ import annotations

import argparse
import csv
import json
import math
from pathlib import Path
import queue
import shutil
import sys
import tempfile
import threading
import time
from collections import deque
from dataclasses import asdict, dataclass
from datetime import datetime, timezone

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from dashboard_view import C, W, H, PORT_CHOICES, SPEED_CHOICES, DashboardView
import ecg_source
import link

FS, WINDOW, REFRESH_EVERY = 250, 1000, 25
ARTWORK = HERE.parent / 'docs' / 'figures' / 's19_heart_atlas.png'
RECORDING_PRESETS = {'synthetic': 'Steady', 'sweep': 'Sweep', 'real': 'Real ECG'}


@dataclass(frozen=True)
class Config:
    port: str = 'fake'
    source: str = 'synthetic'
    seconds: float = 30.0
    speed: float = 1.0
    transport: str = 'auto'
    firmware: str = 'auto'

    def validate(self):
        if not self.port.strip():
            raise ValueError('Enter fake, iss, or a serial port such as COM5.')
        if not math.isfinite(self.seconds) or self.seconds < 1 / FS:
            raise ValueError('Duration must be at least 0.004 seconds.')
        if not math.isfinite(self.speed) or self.speed < 0:
            raise ValueError('Speed must be 0 (fastest) or a positive number.')


def load_samples(config):
    config.validate()
    samples = ecg_source.load(config.source)[:int(config.seconds * FS)]
    if not samples:
        raise ValueError('The selected recording contains no integer samples.')
    if any(not -32768 <= x <= 32767 for x in samples):
        raise ValueError('ECG samples must be signed 16-bit counts (-32768..32767).')
    return samples


class ProtocolAdapter(link.BoardLink):
    """S19-local adapter for the unfinished S18 functions. Same fixed UART API.

    Does not calculate beats: it decodes the board's answers. S18's file is
    unchanged. A completed team link can be selected with --transport team.
    """
    def __init__(self, serial_port):
        self.ser = serial_port

    def send_sample(self, x):
        data = bytes((0xA6, x & 255, (x >> 8) & 255))
        if self.ser.write(data) != len(data):
            raise IOError('The serial port did not accept the complete sample.')

    def read_packet(self):
        raw = self.ser.read(7)
        if len(raw) != 7:
            raise TimeoutError('Expected 7 reply bytes; received %d.' % len(raw))
        if raw[0] != 0xA5:
            raise ValueError('Invalid packet header 0x%02X (expected 0xA5).' % raw[0])
        return link.Packet(int.from_bytes(raw[1:3], 'little', signed=True),
                           int.from_bytes(raw[3:5], 'little'), raw[5] & 1,
                           (raw[5] >> 1) & 1, raw[6])

    def finish(self):
        self.ser.write(b'\xe0')
        line = bytearray()
        while len(line) < 512:
            byte = self.ser.read(1)
            if not byte:
                raise TimeoutError('The board did not send its final summary.')
            line.extend(byte)
            if byte == b'\n':
                words = line.decode('ascii').strip().split()
                if not words or words[0] != 'END':
                    raise ValueError('Invalid board summary header.')
                result = {k: int(v) for k, v in (word.split('=', 1) for word in words[1:])}
                if not {'n', 'beats', 'bpm', 'sw', 'hw', 'mism'} <= result.keys():
                    raise ValueError('Incomplete board summary.')
                if any(v < 0 for v in result.values()):
                    raise ValueError('Negative value in board summary.')
                return result
        raise ValueError('Board summary exceeds 512 bytes.')


def connect(config):
    """Return a BoardLink-compatible object, provenance, and cleanup handle."""
    temporary = None
    provenance = dict(mode='FPGA / UART', cycles='board-reported', firmware='team')
    if config.port == 'fake':
        provenance.update(mode='FAKE / golden model', cycles='nominal model values', firmware='none')
    elif config.port == 'iss':
        provenance.update(mode='ISS / RISC-V simulator', cycles='approximate simulated values')
    # Non-I/O capability probe for the exact placeholder shipped in the kit.
    try:
        ready = link.parse_summary('END n=1 beats=0 bpm=0 sw=436 hw=48 mism=0') == dict(
            n=1, beats=0, bpm=0, sw=436, hw=48, mism=0)
    except Exception:
        ready = False
    adapter = config.transport == 'adapter' or (config.transport == 'auto' and not ready)
    provenance['transport'] = 'S19 protocol adapter' if adapter else 'S18 BoardLink'
    fw = HERE.parent / 'fw'
    reference = config.port == 'iss' and (config.firmware == 'reference' or
                (config.firmware == 'auto' and not all((fw / x).exists() for x in ('imem.hex', 'dmem.hex'))))
    if reference:
        # Supplied reference firmware is isolated; never overwrite the team build.
        temporary = tempfile.TemporaryDirectory(prefix='rvbeat-reference-')
        try:
            for kind in ('imem', 'dmem'):
                shutil.copyfile(fw / 'prebuilt' / (kind + '_ref.hex'), Path(temporary.name) / (kind + '.hex'))
            from rvsim import SimSerial
            board = ProtocolAdapter(SimSerial(fw_dir=temporary.name))
        except Exception:
            temporary.cleanup()
            raise
        provenance.update(firmware='supplied reference images', transport='S19 protocol adapter')
    elif adapter:
        board = ProtocolAdapter(link.open_port(config.port))
    else:
        board = link.BoardLink(config.port)
    return board, provenance, temporary


class Session:
    """Measurements independent of GUI rendering; time comes from sample indexes."""
    def __init__(self, config, total):
        self.config, self.total = config, total
        self.raw = deque([math.nan] * WINDOW, maxlen=WINDOW)
        self.filtered = deque([math.nan] * WINDOW, maxlen=WINDOW)
        self.integrator = deque([math.nan] * WINDOW, maxlen=WINDOW)
        self.rows, self.beats, self.trend = [], [], []
        self.bpm = self.mismatches = self.clipped = 0
        self.summary, self.provenance = {}, {}
        self.phase, self.error, self.summary_issue = 'Ready', '', ''
        self.started_utc = datetime.now(timezone.utc).isoformat()

    @property
    def sent(self):
        return len(self.rows)

    @property
    def elapsed(self):
        return self.sent / FS

    @property
    def rr_ms(self):
        return (self.beats[-1] - self.beats[-2]) * 1000 / FS if len(self.beats) >= 2 else None

    @property
    def mismatch_total(self):
        return max(self.mismatches, self.summary.get('mism', 0))

    @property
    def speedup(self):
        sw, hw = self.summary.get('sw', 0), self.summary.get('hw', 0)
        return sw / hw if hw > 0 and sw > 0 else None

    @property
    def verification(self):
        if self.mismatch_total:
            return 'MISMATCH'
        if self.error:
            return 'LINK ERROR'
        if self.summary_issue:
            return 'CHECK SUMMARY'
        return 'HW = SW / OK' if self.sent else 'Awaiting data'

    def append(self, x, packet):
        index = self.sent
        self.raw.append(x)
        self.filtered.append(packet.filt)
        self.integrator.append(packet.integ)
        self.bpm = packet.bpm
        self.mismatches += bool(packet.mismatch)
        self.clipped += packet.integ == 65535
        if packet.beat:
            self.beats.append(index)
        if packet.bpm and (packet.beat or index % REFRESH_EVERY == 0):
            self.trend.append((index / FS, packet.bpm))
        self.rows.append((index, index / FS, x, packet.filt, packet.integ,
                          int(packet.beat), int(packet.mismatch), packet.bpm))

    def finish(self, summary, stopped=False):
        self.summary = summary
        if not {'n', 'beats', 'bpm', 'mism', 'sw', 'hw'} <= summary.keys():
            self.summary_issue = 'Board summary is incomplete.'
        elif any(summary[k] != v for k, v in dict(n=self.sent, beats=len(self.beats),
                                                   bpm=self.bpm, mism=self.mismatches).items()):
            self.summary_issue = 'Board summary differs from received packets.'
        self.phase = 'Stopped' if stopped else 'Complete'

    def export(self, prefix):
        prefix = Path(prefix)
        prefix.parent.mkdir(parents=True, exist_ok=True)
        csv_path, json_path = Path(str(prefix) + '.csv'), Path(str(prefix) + '.json')
        with csv_path.open('w', newline='', encoding='utf-8') as handle:
            writer = csv.writer(handle)
            writer.writerow(('sample', 'time_s', 'raw_counts', 'filtered_counts',
                             'integrator_u16', 'beat', 'mismatch', 'bpm'))
            writer.writerows(self.rows)
        metadata = dict(config=asdict(self.config), started_utc=self.started_utc,
                        fs_hz=FS, samples=self.sent, beats=len(self.beats),
                        bpm=self.bpm, mismatches=self.mismatch_total, phase=self.phase,
                        verification=self.verification, summary=self.summary,
                        summary_issue=self.summary_issue, error=self.error,
                        provenance=self.provenance, speedup=self.speedup,
                        integrator_ceiling_samples=self.clipped)
        json_path.write_text(json.dumps(metadata, indent=2) + '\n', encoding='utf-8')
        return csv_path, json_path


def stream(config, samples, emit, stop, running):
    """One worker owns the board; callbacks never access the serial port."""
    board, temporary = None, None
    try:
        board, provenance, temporary = connect(config)
        board.reset()
        emit('connected', provenance)
        start, paused_for = time.monotonic(), 0.0
        for index, x in enumerate(samples):
            if stop.is_set():
                break
            pause_start = time.monotonic()
            while not running.wait(.05):
                if stop.is_set():
                    break
            paused_for += time.monotonic() - pause_start
            if stop.is_set():
                break
            if config.speed > 0:
                due = start + paused_for + index / (FS * config.speed)
                if stop.wait(max(0, due - time.monotonic())):
                    break
                if not running.is_set():
                    pause_start = time.monotonic()
                    while not running.wait(.05):
                        if stop.is_set():
                            break
                    paused_for += time.monotonic() - pause_start
                    if stop.is_set():
                        break
            emit('packet', (x, board.process(x)))
        emit('finished', (board.finish(), stop.is_set()))
    except Exception as exc:
        emit('error', '%s: %s' % (type(exc).__name__, exc))
    finally:
        if board is not None:
            try:
                board.close()
            except Exception as exc:
                emit('error', 'Port close failed: %s' % exc)
        if temporary:
            temporary.cleanup()
        emit('closed', None)


class Dashboard(DashboardView):
    """Matplotlib GUI with no required bitmap assets or extra GUI framework."""
    def __init__(self, config, interactive=True, export_prefix=None):
        import matplotlib.pyplot as plt
        self.plt, self.config, self.interactive = plt, config, interactive
        self.export_prefix = export_prefix
        self.events = queue.Queue(maxsize=2000)
        self.stop, self.running = threading.Event(), threading.Event()
        self.running.set()
        self.worker = self.timer = None
        self.session, self.closed = Session(config, 0), False
        self.inputs, self.buttons = {}, {}
        plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 10,
                             'savefig.facecolor': C['page'], 'toolbar': 'None'})
        self.fig = plt.figure(figsize=(W / 100, H / 100), facecolor=C['page'])
        self.fig.canvas.manager.set_window_title('RV-Beat | Group 3 - S19 Shahzaib Ahmed')
        self.fig.canvas.mpl_connect('close_event', self.close)
        self.sample_rate = FS
        self.build_view(ARTWORK, RECORDING_PRESETS, FS, WINDOW)
        self.render()
        if interactive:
            self.timer = self.fig.canvas.new_timer(interval=100)
            self.timer.add_callback(self.tick)
            self.timer.start()

    def message(self, text, error=False):
        self.notice.set_text(text)
        self.notice.set_color(C['bad'] if error else C['sub'])
        if self.interactive:
            self.fig.canvas.draw_idle()

    def select_source(self, source):
        self.inputs['source'].set_val(source)
        self.message('Recording selected for the next session. Stop, then Start / Restart.')

    def update_preset_colours(self, source):
        for key, label in RECORDING_PRESETS.items():
            preset = self.buttons[key]
            selected = key == source.strip()
            preset.color = C['selected'] if selected else C['panel']
            preset.hovercolor = C['selected_hover'] if selected else C['button_hover']
            preset.ax.set_facecolor(preset.color)
            preset.label.set_color(C['green'] if selected else C['ink'])
            preset.label.set_text(f'✓ {label}' if selected else label)
        if self.interactive:
            self.fig.canvas.draw_idle()

    def toggle_art(self, event=None):
        if self.art_layers:
            visible = not self.art_layers[0].get_visible()
            for layer in self.art_layers:
                layer.set_visible(visible)
            self.buttons['art'].label.set_text('Heart art  ·  On' if visible else 'Heart art  ·  Off')
            self.fig.canvas.draw_idle()

    def start(self, event=None):
        if self.worker and self.worker.is_alive():
            self.message('Stop the current session before restarting.', True)
            return
        self.tick()  # Finish consuming the previous session before replacing it.
        try:
            port = self.inputs['port'].text.strip()
            speed = self.inputs['speed'].text.strip()
            config = Config(PORT_CHOICES.get(port, port), self.inputs['source'].text.strip(),
                            float(self.inputs['seconds'].text), float(SPEED_CHOICES.get(speed, speed)),
                            self.config.transport, self.config.firmware)
            samples = load_samples(config)
        except Exception as exc:
            self.message(str(exc), True)
            return
        self.config = config
        self.session = Session(config, len(samples))
        self.session.phase = 'Connecting'
        self.events = queue.Queue(maxsize=2000)
        self.stop.clear()
        self.running.set()
        self.buttons['pause'].label.set_text('Pause  [Space]')
        self.message('')
        self.render()
        self.worker = threading.Thread(target=stream, args=(config, samples, self.emit, self.stop, self.running), daemon=True)
        self.worker.start()

    def emit(self, kind, value):
        # Bounded backpressure; closing the figure always releases the worker.
        while True:
            try:
                self.events.put((kind, value), timeout=.1)
                return
            except queue.Full:
                continue

    def pause(self, event=None):
        if not self.worker or not self.worker.is_alive() or self.stop.is_set():
            return
        if self.running.is_set():
            self.running.clear()
            self.session.phase = 'Paused'
            self.buttons['pause'].label.set_text('Resume  [Space]')
        else:
            self.running.set()
            self.session.phase = 'Streaming'
            self.buttons['pause'].label.set_text('Pause  [Space]')
        self.render()

    def request_stop(self, event=None):
        if self.worker and self.worker.is_alive():
            self.stop.set()
            self.running.set()
            self.session.phase = 'Stopping'
            self.render()

    def key(self, event):
        if self._open_menu is not None:
            if event.key == 'escape':
                self.show_menu()
            return
        if event.inaxes in [w.ax for w in self.inputs.values()]:
            return
        if event.key == ' ':
            self.pause()
        elif event.key == 'escape':
            self.request_stop()

    def close(self, event=None):
        if self.closed:
            return
        self.closed = True
        self.stop.set()
        self.running.set()
        if self.worker and self.worker.is_alive():
            self.session.phase = 'Stopping'
        if self.timer:
            self.timer.stop()
        # Finish while the GUI backend still exists. Qt may destroy its timer
        # as soon as the last native window closes, before plt.show returns.
        if self.worker:
            deadline = time.monotonic() + 3
            while self.worker.is_alive() and time.monotonic() < deadline:
                self.tick()
                self.worker.join(timeout=.05)
        self.tick()

    def tick(self):
        changed = False
        for _ in range(2000):
            try:
                kind, value = self.events.get_nowait()
            except queue.Empty:
                break
            changed = True
            self.consume(kind, value)
        if changed and not self.closed:
            self.render()

    def consume(self, kind, value):
        if kind == 'connected':
            self.session.provenance = value
            if self.session.phase == 'Connecting':
                self.session.phase = 'Streaming'
            print('Connected:', value)
        elif kind == 'packet':
            self.session.append(*value)
        elif kind == 'finished':
            self.session.finish(*value)
            self.buttons['pause'].label.set_text('Pause  [Space]')
            print('Summary:', self.session.summary)
            if self.session.summary_issue:
                self.message(self.session.summary_issue, True)
        elif kind == 'error':
            self.session.error, self.session.phase = value, 'Error'
            self.message(value, True)
            print('Dashboard error:', value, file=sys.stderr)
        elif kind == 'closed' and self.export_prefix:
            self.session.export(self.export_prefix)

    def output_prefix(self):
        folder = HERE.parent / 'dashboard_exports'
        folder.mkdir(exist_ok=True)
        return folder / ('rvbeat_' + datetime.now().strftime('%Y%m%d_%H%M%S_%f'))

    def save_png(self, event=None):
        try:
            path = Path(str(self.output_prefix()) + '.png')
            self.fig.savefig(path, dpi=150)
            self.message('Saved PNG in dashboard_exports/  ·  ' + path.name)
        except Exception as exc:
            self.message('Could not save PNG: %s' % exc, True)

    def export(self, event=None):
        try:
            paths = self.session.export(self.output_prefix())
            self.message('Saved CSV and JSON in dashboard_exports/  ·  ' + paths[0].stem)
        except Exception as exc:
            self.message('Could not export: %s' % exc, True)

    def browse(self, event=None):
        try:
            if 'qt' in self.plt.get_backend().lower():
                from matplotlib.backends.qt_compat import QtWidgets
                path, _ = QtWidgets.QFileDialog.getOpenFileName(
                    self.fig.canvas.manager.window, 'Select a 250 Hz ECG recording',
                    str(HERE / 'data'), 'ECG CSV (*.csv);;All files (*)')
            else:
                from tkinter import Tk, filedialog
                root = Tk()
                root.withdraw()
                try:
                    path = filedialog.askopenfilename(title='Select a 250 Hz ECG recording',
                                                     initialdir=str(HERE / 'data'),
                                                     filetypes=[('ECG CSV', '*.csv'), ('All files', '*.*')])
                finally:
                    root.destroy()
            if path:
                self.inputs['source'].set_val(path)
                self.message('Recording selected. Stop the current session, then restart.')
        except Exception as exc:
            self.message('Browse unavailable; paste the CSV path. %s' % exc, True)


def main(argv=None):
    parser = argparse.ArgumentParser(description='RV-Beat S19 live ECG dashboard')
    parser.add_argument('--port', default='fake', help='fake, iss, COM5, /dev/ttyUSB1, etc.')
    parser.add_argument('--source', default='synthetic', help='synthetic, sweep, real, or a 250 Hz integer CSV path')
    parser.add_argument('--seconds', type=float, default=30)
    parser.add_argument('--speed', type=float, default=1, help='1 = real time, 4 = 4x, 0 = fastest')
    parser.add_argument('--save', help='Save final PNG without opening a window')
    parser.add_argument('--export', metavar='PREFIX', help='Write PREFIX.csv samples and PREFIX.json summary')
    parser.add_argument('--transport', choices=['auto', 'team', 'adapter'], default='auto',
                        help='auto uses S19 adapter while S18 summary parser is unfinished')
    parser.add_argument('--firmware', choices=['auto', 'team', 'reference'], default='auto',
                        help='ISS: auto uses supplied reference images if team images are absent')
    args = parser.parse_args(argv)
    config = Config(args.port, args.source, args.seconds, args.speed, args.transport, args.firmware)
    try:
        samples = load_samples(config)
    except Exception as exc:
        parser.error(str(exc))
    import matplotlib
    if args.save:
        matplotlib.use('Agg')
    app = Dashboard(config, interactive=not args.save, export_prefix=args.export)
    if args.save:
        app.session = Session(config, len(samples))
        app.session.phase = 'Connecting'
        stream(config, samples, app.consume, app.stop, app.running)
        app.render()
        path = Path(args.save)
        path.parent.mkdir(parents=True, exist_ok=True)
        app.fig.savefig(path, dpi=150)
        app.plt.close(app.fig)
        print('Saved:', path)
    else:
        app.fit_desktop()
        app.start()
        try:
            app.plt.show()
        finally:
            app.close()
    return 1 if app.session.error or app.session.mismatch_total or app.session.summary_issue else 0


if __name__ == '__main__':
    sys.exit(main())
