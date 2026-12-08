"""S19 dashboard checks; run: python -m unittest discover -s pc -p test_dashboard.py -v"""
import csv
import json
from pathlib import Path
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

import dashboard as d
import ecg_model


class AdapterTests(unittest.TestCase):
    def test_golden_packets_fake_and_iss(self):
        """Independent golden vectors verify signed data, flags, BPM and summary."""
        samples, expected = d.ecg_source.golden(3000)
        for port in ('fake', 'iss'):
            with self.subTest(port=port):
                board, provenance, temporary = d.connect(d.Config(port=port, speed=0))
                try:
                    board.reset()
                    rr, beats = [], 0
                    for i, x in enumerate(samples):
                        p = board.process(x)
                        if expected['beat'][i]:
                            beats += 1
                            if expected['rr'][i] > 0:
                                rr.append(expected['rr'][i])
                        self.assertEqual(tuple(p), (expected['filt'][i], min(expected['mw'][i], 65535),
                                                   expected['beat'][i], 0, ecg_model.bpm_from_rr(rr)))
                    summary = board.finish()
                    self.assertEqual(summary['n'], len(samples))
                    self.assertEqual(summary['beats'], beats)
                    self.assertEqual(summary['mism'], 0)
                    self.assertGreater(summary['hw'], 0)
                    board.reset()
                    self.assertEqual(board.process(samples[0]).filt, expected['filt'][0])
                finally:
                    board.close()
                    if temporary:
                        temporary.cleanup()

    def test_bad_packet_and_short_reply_raise(self):
        for raw, error in ((b'', TimeoutError), (b'\x00' * 7, ValueError)):
            with self.subTest(raw=raw):
                serial_port = unittest.mock.Mock()
                serial_port.read.return_value = raw
                with self.assertRaises(error):
                    d.ProtocolAdapter(serial_port).read_packet()

    def test_invalid_summary_raises(self):
        for text in (b'END n=1\n', b'WRONG\n', b'END n=-1 beats=0 bpm=0 sw=1 hw=1 mism=0\n'):
            with self.subTest(text=text):
                serial_port = unittest.mock.Mock()
                serial_port.read.side_effect = [bytes([x]) for x in text]
                with self.assertRaises(ValueError):
                    d.ProtocolAdapter(serial_port).finish()

    def test_team_link_can_be_selected_without_edits(self):
        sentinel = object()
        with patch.object(d.link, 'BoardLink', return_value=sentinel) as constructor:
            board, provenance, temporary = d.connect(d.Config(transport='team'))
        self.assertIs(board, sentinel)
        constructor.assert_called_once_with('fake')
        self.assertEqual(provenance['transport'], 'S18 BoardLink')


class SessionTests(unittest.TestCase):
    def test_window_rr_mismatch_and_export(self):
        s = d.Session(d.Config(), 1200)
        for i in range(1200):
            s.append(i, d.link.Packet(-i, i, i in (100, 350, 1100), i == 10, 72))
        self.assertEqual(len(s.raw), d.WINDOW)
        self.assertEqual(s.raw[0], 200)
        self.assertEqual(s.rr_ms, 3000)
        self.assertEqual(s.verification, 'MISMATCH')
        s.finish(dict(n=1200, beats=3, bpm=72, sw=436, hw=48, mism=1))
        self.assertAlmostEqual(s.speedup, 436 / 48)
        with tempfile.TemporaryDirectory() as folder:
            csv_path, json_path = s.export(Path(folder) / 'session')
            with csv_path.open(newline='') as handle:
                rows = list(csv.DictReader(handle))
            metadata = json.loads(json_path.read_text())
            self.assertEqual(len(rows), 1200)
            self.assertEqual(rows[10]['mismatch'], '1')
            self.assertEqual(metadata['mismatches'], 1)
            self.assertEqual(metadata['verification'], 'MISMATCH')

    def test_summary_disagreement_never_shows_ok(self):
        s = d.Session(d.Config(), 1)
        s.append(0, d.link.Packet(0, 0, 0, 0, 0))
        s.finish(dict(n=2, beats=0, bpm=0, sw=0, hw=0, mism=0))
        self.assertEqual(s.verification, 'CHECK SUMMARY')
        self.assertIsNone(s.speedup)
        s.finish(dict(n=1, beats=0, bpm=0, sw=0, hw=0, mism=5))
        self.assertEqual(s.verification, 'MISMATCH')
        self.assertEqual(s.mismatch_total, 5)

    def test_invalid_input_is_rejected(self):
        for config in (d.Config(speed=-1), d.Config(speed=float('nan')),
                       d.Config(seconds=0), d.Config(seconds=float('inf')), d.Config(port='')):
            with self.subTest(config=config), self.assertRaises(ValueError):
                d.load_samples(config)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'bad.csv'
            path.write_text('sample\n40000\n')
            with self.assertRaises(ValueError):
                d.load_samples(d.Config(source=str(path)))


class LifecycleTests(unittest.TestCase):
    def test_visual_controls_do_not_change_received_measurements(self):
        import matplotlib
        matplotlib.use('Agg')
        app = d.Dashboard(d.Config(), interactive=False)
        app.session.append(120, d.link.Packet(-8, 400, 1, 0, 72))
        before = (list(app.session.rows), app.session.config)
        self.assertEqual(app.buttons['synthetic'].label.get_text(), '✓ Steady')
        self.assertTrue(app.art_layers)
        app.toggle_art()
        self.assertTrue(all(not layer.get_visible() for layer in app.art_layers))
        app.select_source('real')
        self.assertEqual(app.inputs['source'].text, 'real')
        self.assertEqual(app.buttons['real'].label.get_text(), '✓ Real ECG')
        self.assertEqual(app.buttons['synthetic'].label.get_text(), 'Steady')
        app.inputs['source'].set_val('custom.csv')
        self.assertEqual(app.buttons['real'].label.get_text(), 'Real ECG')
        self.assertEqual((app.session.rows, app.session.config), before)
        app.toggle_art()
        app.render()
        app.fig.canvas.draw()
        self.assertEqual(app.bpm_text.get_text(), '72')
        self.assertIn('NO MISMATCH FLAGS', app.badge.get_text())
        app.close()
        app.plt.close(app.fig)

    def test_missing_artwork_still_renders_a_functional_dashboard(self):
        import matplotlib
        matplotlib.use('Agg')
        with tempfile.TemporaryDirectory() as folder, patch.object(d, 'ARTWORK', Path(folder) / 'missing.png'):
            app = d.Dashboard(d.Config(), interactive=False)
            self.assertEqual(app.art_layers, [])
            app.session.append(1, d.link.Packet(2, 3, 0, 0, 0))
            app.toggle_art()
            app.render()
            app.fig.canvas.draw()
            self.assertEqual(app.session.sent, 1)
            self.assertEqual(app.session.verification, 'HW = SW / OK')
            app.close()
            app.plt.close(app.fig)

    def test_window_close_keeps_partial_export(self):
        import matplotlib
        matplotlib.use('Agg')
        with tempfile.TemporaryDirectory() as folder:
            prefix = Path(folder) / 'closed_session'
            app = d.Dashboard(d.Config(seconds=60), interactive=False, export_prefix=prefix)
            app.start()
            time.sleep(.08)
            app.close()
            self.assertFalse(app.worker.is_alive())
            self.assertEqual(app.session.phase, 'Stopped')
            metadata = json.loads(Path(str(prefix) + '.json').read_text())
            self.assertGreater(metadata['samples'], 0)
            self.assertLess(metadata['samples'], 15000)
            self.assertEqual(metadata['samples'], metadata['summary']['n'])
            self.assertEqual(metadata['verification'], 'HW = SW / OK')
            app.plt.close(app.fig)

    def test_pause_stop_and_partial_summary(self):
        stop, running, first = threading.Event(), threading.Event(), threading.Event()
        running.set()
        events = []

        def emit(kind, value):
            events.append((kind, value))
            if kind == 'packet':
                running.clear()
                first.set()

        worker = threading.Thread(target=d.stream, args=(d.Config(speed=1), [0] * 1000, emit, stop, running))
        worker.start()
        self.assertTrue(first.wait(3))
        time.sleep(.12)
        self.assertEqual(sum(k == 'packet' for k, _ in events), 1)
        stop.set()
        running.set()
        worker.join(3)
        self.assertFalse(worker.is_alive())
        summary, stopped = next(v for k, v in events if k == 'finished')
        self.assertEqual(summary['n'], 1)
        self.assertTrue(stopped)
        self.assertEqual(events[-1][0], 'closed')

    def test_transport_failure_closes_port(self):
        board = unittest.mock.Mock()
        board.process.side_effect = TimeoutError('unplugged')
        running = threading.Event()
        running.set()
        events = []
        with patch.object(d, 'connect', return_value=(board, {}, None)):
            d.stream(d.Config(speed=0), [1], lambda k, v: events.append((k, v)), threading.Event(), running)
        board.close.assert_called_once()
        self.assertTrue(any(k == 'error' and 'unplugged' in v for k, v in events))
        self.assertEqual(events[-1][0], 'closed')

    def test_real_time_pacing(self):
        running = threading.Event()
        running.set()
        start = time.monotonic()
        d.stream(d.Config(speed=1), [0] * 50, lambda *x: None, threading.Event(), running)
        self.assertGreaterEqual(time.monotonic() - start, .19)


if __name__ == '__main__':
    unittest.main()
