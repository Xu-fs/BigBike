"""Replay the native desktop fixtures with a fixed physics step on both desktops."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get('GODOT', 'godot')


def run(folder, name, fps=60):
    log = folder / f'{name}{fps}.log'
    cmd = [GODOT, '--path', ROOT / 'native', '--log-file', log,
           '--fixed-fps', str(fps), '--quit-after', '80000', '--script', f'res://tests/{name}.gd']
    if name == 'rates' and os.environ.get('BB_DRAW') == '1':
        cmd += ['--disable-vsync', '--resolution', '480x270']
    else:
        cmd.append('--headless')
    result = subprocess.run(cmd, env=dict(os.environ, BB_CSV=str(folder / 'contact.csv')),
                            stdout=subprocess.DEVNULL, timeout=120)
    data = log.read_text(encoding='utf-8', errors='replace')
    if result.returncode or 'ERROR:' in data or 'FAIL ' in data:
        raise RuntimeError(data[-2400:])
    for test, marker in [('desktop_input', 'desktop input checks finished'), ('turn_guide', 'guide checks finished')]:
        if name == test and marker not in data:
            raise RuntimeError(f'{test} replay did not reach its final check')
    if name == 'network':
        rows = (folder / 'contact.csv').read_text().splitlines()
        assert len(rows)==61 and all(row.split(',')[9]=='0' for row in rows[1:])
        print('Network worst conditions', rows[-5], rows[-1])
    if name != 'rates':
        print('PASS', name)
        if name in ('turn', 'brake', 'recovery', 'comfort', 'clock_sync', 'transport', 'feedback', 'network', 'practice'):
            print(data.strip())
    return [json.loads(line[5:]) for line in data.splitlines() if line.startswith('RATE ')]


def compare(folder):
    results = {}
    for fps in (60, 30, 144):
        records = run(folder, 'rates', fps)
        assert len(records) == 8, records
        for row in records:
            key = row['grade'], row['leg'], fps
            assert key not in results
            results[key] = row
    print('grade,host_leg,fps,frames,meters,mean_rad_s,peak_rad_s,left,right,delta_m,delta_mean,delta_peak')
    for (grade, leg, fps), row in sorted(results.items()):
        ref = results[grade, 1, 60]
        values = [row[k] for k in ('meters', 'omega', 'peak')]
        errors = [row[k]-ref[k] for k in ('meters', 'omega', 'peak')]
        print(grade, leg, fps, row['frames'], *[round(x, 7) for x in values], *row['valid'],
              *[round(x, 8) for x in errors], sep=',')
        assert row['ticks'] == 600 and abs(row['frames'] - 10 * fps) <= 3, row
        assert row['held_ticks'] == 584, row
        assert row['valid'] == [9, 8] and row['meters'] > 0, row
        assert all(abs(x) <= limit for x, limit in zip(errors, (.01, .001, .01))), row


if __name__ == '__main__':
    # Windows CI redirects stdout to a pipe that can default to cp1252.
    sys.stdout.reconfigure(encoding='utf-8')
    with tempfile.TemporaryDirectory() as work:
        # course_modules instantiates the HUD. Export builds import only their staging copy.
        subprocess.run([GODOT, '--headless', '--path', ROOT / 'native', '--import',
                        '--log-file', Path(work) / 'import.log'], check=True, timeout=120)
        for test in ('bench', 'drive', 'replay', 'window', 'turn', 'brake', 'recovery', 'comfort', 'clock_sync', 'transport', 'feedback', 'network', 'course_modules', 'practice', 'practice_records', 'desktop_input', 'turn_guide'):
            run(Path(work), test)
        compare(Path(work))
