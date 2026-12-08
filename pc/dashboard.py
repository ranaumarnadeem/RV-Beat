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
import ecg_source
import link

FS, WINDOW, REFRESH_EVERY = 250, 1000, 25
ARTWORK = HERE.parent / 'docs' / 'figures' / 's19_heart_atlas.png'
C = dict(page='#0a1220', panel='#121f32', plot='#0d192a', edge='#24364c',
         ink='#eff6ff', sub='#b0c0d4', grid='#273952', raw='#9fbee9',
         filt='#57e3cc', integ='#c3b1ff', bad='#ff8b96', warn='#ffd18b',
         selected='#174643', selected_hover='#215854', button_hover='#344b65')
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


class Dashboard:
    """Matplotlib GUI with no required bitmap assets or extra GUI framework."""
    def __init__(self, config, interactive=True, export_prefix=None):
        import matplotlib.pyplot as plt
        from matplotlib.patches import FancyBboxPatch, Rectangle
        from matplotlib.widgets import Button, TextBox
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
        self.fig = plt.figure(figsize=(15.6, 9.2), facecolor=C['page'])
        self.fig.canvas.manager.set_window_title('RV-Beat | Group 3 - S19 Shahzaib Ahmed')
        self.fig.canvas.mpl_connect('close_event', self.close)
        self.art_layers = []
        # A quiet radial backdrop and isolated artwork sit behind solid charts.
        import numpy as np
        yy, xx = np.mgrid[0:1:250j, 0:1:440j]
        glow = np.exp(-((xx - .84) ** 2 / .10 + (yy - .10) ** 2 / .14))
        base = np.array([10, 18, 32]) / 255
        gradient = base + glow[..., None] * np.array([.005, .065, .064])
        background_ax = self.fig.add_axes([0, 0, 1, 1], zorder=-20)
        background_ax.imshow(gradient, extent=(0, 1, 0, 1), aspect='auto')
        background_ax.set_axis_off()
        try:
            artwork = plt.imread(ARTWORK)
            for bounds, opacity, order in (([.59, .18, .43, .80], .075, -10),
                                             ([.85, .874, .12, .12], .85, -2),
                                             ([.371, .757, .077, .099], .22, -.5)):
                art_ax = self.fig.add_axes(bounds, zorder=order)
                art_ax.imshow(artwork, alpha=opacity, aspect='equal')
                art_ax.set_axis_off()
                self.art_layers.append(art_ax)
        except (OSError, ValueError):
            pass  # The functional dashboard also works without decorative art.

        def text(x, y, value, size=10, color='ink', **kw):
            return self.fig.text(x, y, value, color=C.get(color, color), fontsize=size, **kw)

        def card(x, y, w, h):
            self.fig.add_artist(FancyBboxPatch((x, y), w, h,
                boxstyle='round,pad=0.005,rounding_size=0.012', transform=self.fig.transFigure,
                facecolor=C['panel'], edgecolor=C['edge'], linewidth=.8, zorder=-1))

        text(.027, .944, 'RV-BEAT', 26, weight='bold')
        text(.190, .948, 'RISC-V  /  FPGA HEARTBEAT MONITOR', 9, 'sub')
        text(.812, .951, 'GROUP 3  /  S19  SHAHZAIB AHMED', 9, 'sub', ha='right')
        self.mode_text = text(.027, .906, 'Awaiting board connection', 10, 'sub')
        self.badge = text(.812, .906, 'READY', 10, 'filt', ha='right', weight='bold',
                          bbox=dict(boxstyle='round,pad=.65,rounding_size=.7', fc='#103331', ec='#23534f', lw=.7))
        card(.023, .109, .190, .757)
        text(.038, .833, 'SESSION CONTROL', 11, weight='bold')
        text(.038, .806, '250 Hz  |  UART 115200', 9, 'sub')
        fields = [('port', 'Board / port', config.port, .732),
                  ('source', 'Recording / CSV path', config.source, .639),
                  ('seconds', 'Duration (seconds)', str(config.seconds), .530),
                  ('speed', 'Speed (1 = live, 0 = fastest)', str(config.speed), .437)]
        for key, label, value, y in fields:
            text(.038, y + .049, label, 9, 'sub')
            ax = self.fig.add_axes([.038, y, .160, .038])
            widget = TextBox(ax, '', initial=value, color=C['plot'], hovercolor=C['edge'])
            widget.text_disp.set_color(C['ink'])
            widget.text_disp.set_fontsize(10)
            widget.cursor.set_color(C['filt'])
            for spine in ax.spines.values():
                spine.set_color(C['edge'])
            widget.set_active(interactive)
            self.inputs[key] = widget

        def button(name, label, bounds, callback, primary=False):
            ax = self.fig.add_axes(bounds)
            b = Button(ax, label, color=C['filt'] if primary else C['edge'],
                       hovercolor='#85f1df' if primary else C['button_hover'])
            b.label.set_color(C['page'] if primary else C['ink'])
            b.label.set_fontsize(9)
            b.label.set_weight('bold')
            for spine in ax.spines.values():
                spine.set_visible(False)
            b.on_clicked(callback)
            b.set_active(interactive)
            self.buttons[name] = b

        for (key, label), x in zip(RECORDING_PRESETS.items(), (.038, .093, .148)):
            button(key, label, [x, .603, .050, .026], lambda event, source=key: self.select_source(source))
            self.buttons[key].label.set_fontsize(7.5)
        self.inputs['source'].on_text_change(self.update_preset_colours)
        self.update_preset_colours(config.source)
        button('start', 'Start / Restart', [.038, .368, .160, .043], self.start, True)
        button('pause', 'Pause', [.038, .311, .075, .039], self.pause)
        button('stop', 'Stop', [.122, .311, .076, .039], self.request_stop)
        button('png', 'Save PNG', [.038, .254, .075, .039], self.save_png)
        button('csv', 'Export data', [.122, .254, .076, .039], self.export)
        button('browse', 'Browse CSV...', [.038, .200, .160, .035], self.browse)
        text(.038, .181, 'Change settings, then restart.', 8, 'sub')
        button('art', 'Heart art: ON' if self.art_layers else 'Heart art: OFF',
               [.038, .142, .160, .027], self.toggle_art)
        text(.038, .123, 'Space: pause   Esc: stop', 8, 'sub')
        self.fig.canvas.mpl_connect('key_press_event', self.key)
        for x, w in ((.238, .215), (.472, .147), (.638, .147), (.804, .170)):
            card(x, .752, w, .114)
        text(.254, .837, 'HEART RATE', 9, 'sub', weight='bold')
        self.bpm_text = text(.254, .778, '--', 34, 'filt', weight='bold')
        text(.354, .780, 'BPM', 10, 'sub')
        text(.487, .837, 'RECORDING TIME', 9, 'sub', weight='bold')
        self.time_text = text(.487, .789, '0.0 s', 23, weight='bold')
        text(.653, .837, 'DETECTED BEATS', 9, 'sub', weight='bold')
        self.beat_text = text(.653, .789, '0', 23, weight='bold')
        text(.819, .837, 'MISMATCH FLAGS', 9, 'sub', weight='bold')
        self.mismatch_text = text(.819, .789, '0', 23, 'filt', weight='bold')
        card(.238, .407, .736, .314)
        text(.254, .688, 'ECG WAVEFORM', 11, weight='bold')
        text(.957, .688, 'LAST 4 SECONDS', 9, 'sub', ha='right')
        self.ax_ecg = self.fig.add_axes([.283, .455, .674, .187])
        self.style_axis(self.ax_ecg, 'mV', (-4, 0))
        self.ax_ecg.set_ylim(-.5, 1.5)
        self.ax_ecg.set_xticks([-4, -3, -2, -1, 0])
        times = [(i - WINDOW + 1) / FS for i in range(WINDOW)]
        self.raw_line, = self.ax_ecg.plot(times, [math.nan] * WINDOW, color=C['raw'], lw=1.1, label='Raw ECG')
        self.filt_line, = self.ax_ecg.plot(times, [math.nan] * WINDOW, color=C['filt'], lw=1.7, label='FIR-filtered ECG')
        self.filt_glow, = self.ax_ecg.plot(times, [math.nan] * WINDOW, color=C['filt'], lw=5, alpha=.10, zorder=1)
        self.ecg_markers, = self.ax_ecg.plot([], [], color=C['bad'], lw=1, ls='--', alpha=.9,
                                          transform=self.ax_ecg.get_xaxis_transform(), label='Beat detected')
        self.beat_points, = self.ax_ecg.plot([], [], color=C['bad'], marker='v', ms=5, ls='none',
                                           transform=self.ax_ecg.get_xaxis_transform())
        from matplotlib.ticker import AutoMinorLocator, MultipleLocator
        self.ax_ecg.xaxis.set_minor_locator(MultipleLocator(.2))
        self.ax_ecg.yaxis.set_minor_locator(AutoMinorLocator(2))
        self.ax_ecg.grid(which='minor', color=C['grid'], lw=.4, alpha=.4)
        self.ax_ecg.tick_params(which='minor', length=0)
        self.ax_ecg.legend(loc='upper left', bbox_to_anchor=(-.01, 1.22), ncol=3,
                           fontsize=9, frameon=False, labelcolor='linecolor')
        self.ax_ecg.set_xlabel('Seconds relative to latest sample', fontsize=8, color=C['sub'])
        card(.238, .109, .446, .264)
        card(.703, .109, .271, .264)
        text(.254, .339, 'MOVING-WINDOW INTEGRATOR', 11, 'integ', weight='bold')
        text(.720, .339, 'HEART-RATE TREND', 11, 'filt', weight='bold')
        self.ax_integ = self.fig.add_axes([.283, .162, .382, .137])
        self.style_axis(self.ax_integ, 'Counts', (-4, 0))
        self.ax_integ.set_ylim(0, 10000)
        self.ax_integ.set_xticks([-4, -3, -2, -1, 0])
        self.ax_integ.set_xlabel('Seconds relative to latest sample', fontsize=8, color=C['sub'])
        self.integ_line, = self.ax_integ.plot(times, [math.nan] * WINDOW, color=C['integ'], lw=1.4)
        self.integ_glow, = self.ax_integ.plot(times, [math.nan] * WINDOW, color=C['integ'], lw=5, alpha=.10, zorder=1)
        self.integ_markers, = self.ax_integ.plot([], [], color=C['bad'], lw=1, ls='--', alpha=.9,
                                              transform=self.ax_integ.get_xaxis_transform())
        self.ax_trend = self.fig.add_axes([.742, .162, .215, .137])
        self.style_axis(self.ax_trend, 'BPM', (0, max(1, config.seconds)))
        self.ax_trend.set_ylim(40, 120)
        self.ax_trend.set_xlabel('Recording time (s)', fontsize=8, color=C['sub'])
        self.trend_line, = self.ax_trend.plot([], [], color=C['filt'], lw=1.7, drawstyle='steps-post')
        self.details = text(.243, .075, '250 samples/s  |  31-tap FIR  >  derivative + square  >  32-sample average  >  peak detector', 9, 'sub')
        self.cycle_text = text(.243, .045, 'Cycle counts available at the end of the session.', 10, 'sub')
        self.cycle_bars_ax = self.fig.add_axes([.812, .037, .160, .034])
        self.cycle_bars_ax.set_axis_off()
        self.cycle_bars_ax.set_xlim(-.19, 1.05)
        self.cycle_bars_ax.set_ylim(-.5, 1.5)
        self.cycle_bars = self.cycle_bars_ax.barh([1, 0], [0, 0], height=.50, color=[C['raw'], C['filt']])
        for y, label in ((1, 'SW'), (0, 'HW')):
            self.cycle_bars_ax.text(-.05, y, label, ha='right', va='center', fontsize=7, color=C['sub'])
        self.cycle_bars_ax.set_visible(False)
        self.notice = text(.974, .016, 'Teaching detector  /  not for clinical use', 8, 'sub', ha='right')
        track = Rectangle((.238, .387), .736, .004, transform=self.fig.transFigure,
                          facecolor=C['edge'], edgecolor='none')
        self.fig.add_artist(track)
        self.progress = Rectangle((.238, .387), 0, .004, transform=self.fig.transFigure,
                                  facecolor=C['filt'], edgecolor='none')
        self.fig.add_artist(self.progress)
        if interactive:
            self.timer = self.fig.canvas.new_timer(interval=100)
            self.timer.add_callback(self.tick)
            self.timer.start()

    def style_axis(self, ax, label, xlim):
        ax.set_facecolor(C['plot'])
        ax.set_xlim(*xlim)
        ax.grid(color=C['grid'], lw=.7)
        ax.set_axisbelow(True)
        ax.tick_params(colors=C['sub'], labelsize=8, length=0, pad=5)
        ax.set_ylabel(label, fontsize=8, color=C['sub'])
        for spine in ax.spines.values():
            spine.set_color(C['edge'])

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
            preset.color = C['selected'] if selected else C['edge']
            preset.hovercolor = C['selected_hover'] if selected else C['button_hover']
            preset.ax.set_facecolor(preset.color)
            preset.label.set_color(C['filt'] if selected else C['ink'])
            preset.label.set_text(f'✓ {label}' if selected else label)
        if self.interactive:
            self.fig.canvas.draw_idle()

    def toggle_art(self, event=None):
        if self.art_layers:
            visible = not self.art_layers[0].get_visible()
            for layer in self.art_layers:
                layer.set_visible(visible)
            self.buttons['art'].label.set_text('Heart art: ON' if visible else 'Heart art: OFF')
            self.fig.canvas.draw_idle()

    def start(self, event=None):
        if self.worker and self.worker.is_alive():
            self.message('Stop the current session before restarting.', True)
            return
        self.tick()  # Finish consuming the previous session before replacing it.
        try:
            config = Config(self.inputs['port'].text.strip(), self.inputs['source'].text.strip(),
                            float(self.inputs['seconds'].text), float(self.inputs['speed'].text),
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
        self.buttons['pause'].label.set_text('Pause')
        self.message('Streaming the selected recording. Red lines mark detector events.')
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
            self.buttons['pause'].label.set_text('Resume')
        else:
            self.running.set()
            self.session.phase = 'Streaming'
            self.buttons['pause'].label.set_text('Pause')
        self.render()

    def request_stop(self, event=None):
        if self.worker and self.worker.is_alive():
            self.stop.set()
            self.running.set()
            self.session.phase = 'Stopping'
            self.render()

    def key(self, event):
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
            self.buttons['pause'].label.set_text('Pause')
            print('Summary:', self.session.summary)
            if self.session.summary_issue:
                self.message(self.session.summary_issue, True)
        elif kind == 'error':
            self.session.error, self.session.phase = value, 'Error'
            self.message(value, True)
            print('Dashboard error:', value, file=sys.stderr)
        elif kind == 'closed' and self.export_prefix:
            self.session.export(self.export_prefix)

    def render(self):
        s = self.session
        self.bpm_text.set_text(str(s.bpm) if s.bpm else '--')
        self.time_text.set_text('%.1f s' % s.elapsed)
        self.beat_text.set_text(str(len(s.beats)))
        self.mismatch_text.set_text(str(s.mismatch_total))
        failed = s.mismatch_total or s.error or s.summary_issue
        self.mismatch_text.set_color(C['bad'] if s.mismatch_total else C['sub'])
        verification = s.verification
        if verification == 'HW = SW / OK' and s.config.port in ('fake', 'iss'):
            verification = 'NO MISMATCH FLAGS'
        self.badge.set_text('%s   |   %s' % (s.phase.upper(), verification))
        if failed:
            badge_colours = (C['bad'], '#3a1d2b', '#71303e')
        elif s.phase in ('Paused', 'Stopping'):
            badge_colours = (C['warn'], '#382b20', '#6a5033')
        else:
            badge_colours = (C['filt'], '#103331', '#23534f')
        foreground, background, border = badge_colours
        self.badge.set_color(foreground)
        self.badge.get_bbox_patch().set_facecolor(background)
        self.badge.get_bbox_patch().set_edgecolor(border)
        self.raw_line.set_ydata([x / 1000 for x in s.raw])
        self.filt_line.set_ydata([x / 1000 for x in s.filtered])
        self.filt_glow.set_ydata(self.filt_line.get_ydata())
        self.integ_line.set_ydata(list(s.integrator))
        self.integ_glow.set_ydata(list(s.integrator))
        valid = [x / 1000 for x in list(s.raw) + list(s.filtered) if math.isfinite(x)]
        if valid:
            lo, hi = min(valid), max(valid)
            pad = max(.1, (hi - lo) * .15)
            self.ax_ecg.set_ylim(lo - pad, hi + pad)
        integ = [x for x in s.integrator if math.isfinite(x)]
        self.ax_integ.set_ylim(0, max(100, max(integ, default=0) * 1.2))
        positions = [(i - s.sent + 1) / FS for i in s.beats if i >= s.sent - WINDOW]
        xs, ys = [], []
        for position in positions:
            xs.extend((position, position, math.nan))
            ys.extend((0, 1, math.nan))
        self.ecg_markers.set_data(xs, ys)
        self.integ_markers.set_data(xs, ys)
        self.beat_points.set_data(positions, [.97] * len(positions))
        self.trend_line.set_data([t for t, _ in s.trend], [b for _, b in s.trend])
        self.ax_trend.set_xlim(0, max(1, s.total / FS))
        bpms = [b for _, b in s.trend]
        self.ax_trend.set_ylim(min(40, min(bpms, default=40) - 10), max(120, max(bpms, default=120) + 10))
        rr = '%.0f ms' % s.rr_ms if s.rr_ms is not None else 'awaiting 2 beats'
        mode = 'ISS / reference firmware' if s.provenance.get('firmware') == 'supplied reference images' else s.provenance.get('mode', 'Not connected')
        self.mode_text.set_text(mode)
        self.details.set_text('%s samples   |   Last RR: %s   |   Integrator ceiling: %d samples' %
                              (format(s.sent, ','), rr, s.clipped))
        if s.summary:
            ratio = '%.1fx speed-up' % s.speedup if s.speedup is not None else 'speed-up unavailable'
            self.cycle_text.set_text('SW %s  /  HW %s cycles/sample  /  %s  [%s]' %
                                    (s.summary.get('sw', '--'), s.summary.get('hw', '--'), ratio,
                                     s.provenance.get('cycles', 'unknown')))
            self.cycle_text.set_fontsize(9)
            self.cycle_text.set_color(C['filt'])
            maximum = max(s.summary.get('sw', 0), s.summary.get('hw', 0), 1)
            for bar, key in zip(self.cycle_bars, ('sw', 'hw')):
                bar.set_width(s.summary.get(key, 0) / maximum)
            self.cycle_bars_ax.set_visible(True)
        else:
            self.cycle_text.set_text('Cycle counts available at the end of the session.')
            self.cycle_text.set_color(C['sub'])
            self.cycle_bars_ax.set_visible(False)
        self.progress.set_width(.736 * s.sent / s.total if s.total else 0)
        if s.provenance.get('firmware') == 'supplied reference images' and not s.error and not s.summary_issue:
            self.message('ISS uses supplied reference firmware images; cycle counts are approximate.')
        if self.interactive:
            self.fig.canvas.draw_idle()

    def output_prefix(self):
        folder = HERE.parent / 'dashboard_exports'
        folder.mkdir(exist_ok=True)
        return folder / ('rvbeat_' + datetime.now().strftime('%Y%m%d_%H%M%S_%f'))

    def save_png(self, event=None):
        try:
            path = Path(str(self.output_prefix()) + '.png')
            self.fig.savefig(path, dpi=150)
            self.message('Saved PNG: ' + str(path))
        except Exception as exc:
            self.message('Could not save PNG: %s' % exc, True)

    def export(self, event=None):
        try:
            paths = self.session.export(self.output_prefix())
            self.message('Saved CSV + JSON: ' + str(paths[0].parent))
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
        app.start()
        try:
            app.plt.show()
        finally:
            app.close()
    return 1 if app.session.error or app.session.mismatch_total or app.session.summary_issue else 0


if __name__ == '__main__':
    sys.exit(main())
