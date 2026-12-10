"""Run all six acceptance captures and compare every exported row to the model."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

PROJECT = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output', type=Path, default=PROJECT / 'dashboard_exports' / 'acceptance',
                    help='Destination for six captures, data exports, logs and matrix.json')
DEST = parser.parse_args().output.resolve()
if not __debug__:
    raise RuntimeError('Run without -O; the acceptance checks require assertions.')
DEST.mkdir(parents=True, exist_ok=True)
sys.path[:0] = [str(PROJECT / 'pc'), str(PROJECT / 'tools')]
import ecg_source
import ecg_model

results = []
for port in ('fake', 'iss'):
    for source in ('synthetic', 'sweep', 'real'):
        name = port + '_' + source
        prefix = DEST / name
        cmd = [sys.executable, str(PROJECT / 'pc/dashboard.py'), '--port', port,
               '--source', source, '--seconds', '60', '--speed', '0',
               '--save', str(prefix) + '.png', '--export', str(prefix)]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
        (DEST / (name + '.log')).write_text(proc.stdout + proc.stderr, encoding='utf-8')
        if proc.returncode:
            raise RuntimeError(name + ': ' + proc.stderr)
        xs = ecg_source.load(source)
        expected = ecg_model.run(xs)
        with Path(str(prefix) + '.csv').open(newline='') as handle:
            rows = list(csv.DictReader(handle))
        assert len(rows) == len(xs), name
        rr = []
        for i, row in enumerate(rows):
            if expected['beat'][i] and expected['rr'][i] > 0:
                rr.append(expected['rr'][i])
            assert int(row['raw_counts']) == xs[i], (name, i, 'raw')
            assert int(row['filtered_counts']) == expected['filt'][i], (name, i, 'filt')
            assert int(row['integrator_u16']) == min(expected['mw'][i], 65535), (name, i, 'integ')
            assert int(row['beat']) == expected['beat'][i], (name, i, 'beat')
            assert int(row['bpm']) == ecg_model.bpm_from_rr(rr), (name, i, 'bpm')
            assert int(row['mismatch']) == 0, (name, i, 'mismatch')
        metadata = json.loads(Path(str(prefix) + '.json').read_text())
        assert metadata['summary']['n'] == len(xs)
        assert metadata['summary']['beats'] == sum(expected['beat'])
        assert metadata['verification'] == 'HW = SW / OK'
        result = dict(case=name, samples=len(xs), beats=metadata['beats'],
                      bpm=metadata['bpm'], mismatches=metadata['mismatches'], result='PASS',
                      provenance=metadata['provenance'])
        results.append(result)
        print('PASS %s: %d samples, %d beats, %d bpm, zero mismatches' %
              (name, len(xs), metadata['beats'], metadata['bpm']), flush=True)
(DEST / 'matrix.json').write_text(json.dumps(results, indent=2) + '\n', encoding='utf-8')
print('ACCEPTANCE MATRIX: PASS (all 6 runs, every sample checked)')
