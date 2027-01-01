"""Exercise the native players as separate processes with real ENet loopback traffic."""
import argparse
import json
import os
import re
from pathlib import Path
import socket
import shutil
import statistics
import subprocess
import tempfile
import time

import compare_pair
from phase_probe import check_phase

parser = argparse.ArgumentParser()
parser.add_argument('--app', type=Path, required=True)
parser.add_argument('--project', type=Path)
parser.add_argument('--mailbox-only', action='store_true', help='Check that an empty command cannot consume a sequence number')
parser.add_argument('--foundation-only', action='store_true', help='Check ride statistics across packet loss, rejoin and replay')
parser.add_argument('--finish', action='store_true', help='Ride the full park with each host, including a fall and reset')
parser.add_argument('--experience-only', action='store_true', help='Exercise finish records and cooperative replay with a QA-only terminal fixture')
parser.add_argument('--recovery-only', action='store_true', help='Exercise a real 30 s seat expiry')
parser.add_argument('--phase-only', action='store_true', help='Stop each lap after the two warm-up strokes')
parser.add_argument('--phase-trace', type=Path, help='Append paired samples to a JSON Lines file')
parser.add_argument('--route', choices=('ridge','cut','forest','forest-jump'), help='Ride a test fork or Forest Bridge with paired clients')
parser.add_argument('--cycles', type=int, default=10)
parser.add_argument('--pair-dir', type=Path, help='Keep opt-in, filtered comparison logs for the two riders')
parser.add_argument('--capture-dir',type=Path,help='Run visible windows and save paired screenshots here')
args = parser.parse_args()
if args.pair_dir:
    args.pair_dir.mkdir(exist_ok=True,parents=True)
if args.capture_dir:
    args.capture_dir.mkdir(exist_ok=True,parents=True)
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
    s.bind(('127.0.0.1', 0))
    port = s.getsockname()[1]


def save_pairs(log):
    # A terminal save callback can follow the next opening. Route it by its
    # own ID. Only copy opt-in records, never the engine log or mailbox state.
    runs = {}
    for line in log.splitlines():
        if line.startswith('BB_RUN '):
            current = line[7:]
            assert re.fullmatch('[a-f0-9]{32}', current) and current not in runs, current
            runs[current] = [line]
        elif line.startswith('BB_PAIR '):
            runs[current].append(line)
        elif line.startswith('BB_FOUNDATION '):
            runs[json.loads(line.split(maxsplit=1)[1])['run_id']].append(line)
    for run_id, lines in runs.items():
        sample = next((json.loads(line[8:]) for line in lines if line.startswith('BB_PAIR ')), None)
        if sample is None:
            continue
        folder = args.pair_dir / run_id
        folder.mkdir(exist_ok=True)
        path = folder / ('host.log' if sample['host'] else 'guest.log')
        with path.open('x', encoding='utf-8') as stream:
            stream.write('\n'.join(lines) + '\n')


class Client:
    def __init__(self, folder, name):
        self.path = Path(folder) / name
        self.path.mkdir()
        self.n = 0
        cmd = [args.app.resolve(), '--log-file', self.path / 'godot.log']
        if not args.capture_dir or name in ['spare', 'wrong']:
            cmd.append('--headless')
        if args.project:
            cmd.extend(['--path', args.project.resolve()])
        if args.route in ('forest', 'forest-jump'):
            cmd.append('res://levels/forest_bridge/forest_bridge.tscn')
        cmd.extend(['--', '--bb-test'])
        if args.route == 'forest-jump':
            cmd.append('--bb-jump')
        if args.route in ('ridge', 'cut'):
            cmd.append('--bb-route=' + args.route)
        if args.pair_dir and name in ('one','two'):
            cmd.append('--bb-observe')
        self.p = subprocess.Popen(cmd, cwd=self.path, env=dict(os.environ, BB_QA_DIR=str(self.path),
                                  BB_QA_PORT=str(port)), stdout=subprocess.DEVNULL)
        self.wait(timeout=30,state=0)

    def send(self, message):
        tmp = self.path / 'tmp'
        tmp.write_text(message, encoding='utf-8')
        tmp.rename(self.path / f'{self.n}.cmd')
        self.n += 1

    def wait(self, timeout=10, *, min_tick=None, min_deferred_reads=0, **expected):
        deadline = time.monotonic()+timeout
        state = None
        while time.monotonic() < deadline and self.p.poll() is None:
            try:
                state = json.loads((self.path / 'state.json').read_text(encoding='utf-8'))
            except (OSError, ValueError):
                time.sleep(.01)
                continue
            if min_tick is not None and state['tick'] < min_tick:
                time.sleep(.01)
                continue
            if state.get('deferred_reads', 0) < min_deferred_reads:
                time.sleep(.01)
                continue
            if state['seq'] == self.n and all(state[k] == v for k,v in expected.items()):
                assert state['riders'] == 1, state
                return state
            time.sleep(.01)
        raise AssertionError((self.path.name, {'seq': self.n, **expected}, state, self.p.poll()))

    def close(self):
        if self.p.poll() is None:
            self.send('quit')
            try:
                self.p.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self.p.kill()
                self.p.wait()
        log = (self.path/'godot.log').read_text(encoding='utf-8',errors='replace')
        if args.pair_dir and self.path.name in ('one','two'):
            save_pairs(log)
        if 'ERROR:' in log or 'above the MTU' in log or self.p.returncode:
            print(log[-2200:])
            return False
        return True


finished = {}


def saved_archive(player, run_id, host, settlements):
    state = player.wait(run_id=run_id, ride_status='finished', done=True, settled=settlements)
    revision = state['profile_revision']
    state = player.wait(run_id=run_id, ride_status='finished', profile_revision=revision,
                        saved_revision=revision, settled=settlements)
    root = player.path / 'ride-foundation'
    history = root / 'ride-history'
    profile = json.loads((root / 'player-profile.json').read_text(encoding='utf-8'))
    index = json.loads((history / 'index.json').read_text(encoding='utf-8'))['runs']
    row = index[run_id]
    summary = row['summary']
    cursor = profile['cursor']
    assert cursor['run_id'] == profile['last_closed'] == row['run_id'] == run_id
    assert cursor['status'] == summary['status'] == 'finished'
    assert cursor['seq'] == state['confirmed_seq'] == summary['seq']
    assert row['revision'] == profile['revision'] == revision and row['profile'] == profile['checksum']
    assert all(summary[k] == state['ride'][k] for k in compare_pair.TEAM)
    leg = cursor['local_leg']
    assert leg == row['local_leg'] == state['role'][0 if host else 1] - 1
    totals, base = profile['totals'], state['initial_totals']
    personal = {k: totals[k] - base[k] for k in ('ticks','mm','valid','rescues')}
    assert all(cursor[k] == value for k, value in personal.items())
    assert totals['best'] == max(base['best'], summary['best'])
    events, track = [], []
    for name in row['blocks']:
        items = json.loads((history / run_id / name).read_text(encoding='utf-8'))
        assert all(item['run_id'] == run_id for item in items)
        (events if name.startswith('events-') else track).extend(items)
    assert [e['seq'] for e in events] == list(range(1, int(summary['seq']) + 1))
    assert sum(e['kind'] == 'finish' for e in events) == 1
    ticks = [int(point['tick']) for point in track]
    for gap in row['gaps']:
        assert gap['track'], gap
        ticks.extend(range(int(gap['first']), int(gap['last']) + 1, 12))
    assert sorted(ticks) == list(range(12, int(summary['tick']) + 1, 12)), (run_id, row['gaps'])
    evidence = {k: summary[k] for k in compare_pair.TEAM}
    evidence.update(host=host, seat=leg+1, revision=revision, config=summary['meta']['config'],
                    personal=personal, finishes=totals['finishes']-base['finishes'],
                    archives=sum(r['run_id'] == run_id for r in index.values()), track_gaps=len(row['gaps']))
    metrics = state['metrics']
    assert metrics['writes'] and metrics['frames'] and (not host or 0 < metrics['ride_max_bytes'] <= 1000)
    print('MEASURE', run_id, player.path.name, metrics)
    return evidence


def archive_pair(a, b, run_id, host_settlements=1):
    host = saved_archive(a, run_id, True, host_settlements)
    guest = saved_archive(b, run_id, False, 1)
    compare_pair.assert_foundation_pair(host, guest)
    assert run_id not in finished
    finished[run_id] = host, guest
    print('PASS foundation archive', run_id, 'seat', host['seat'], host['personal'], guest['personal'])
    return host, guest


def check_observations():
    for run_id, (host, guest) in finished.items():
        folder = args.pair_dir / run_id
        samples = []
        for name, archived in (('host.log',host), ('guest.log',guest)):
            path = folder / name
            rows = compare_pair.read(path, archived['host'], archived['seat'])
            observed = compare_pair.read_foundation(path, rows)
            assert observed == archived, (observed, archived)
            samples.append(rows)
        result = compare_pair.compare(*samples)
        assert result['matching_finish'], result
        print('PASS observed pair', folder, 'host-leg', 'left' if host['seat'] == 1 else 'right')


def lap(a, b, side):
    a.send('click 创建房间')
    a.wait(state=2)
    b.send('click 加入房间')
    b.wait(state=2)
    a.send(f'seat {side}')
    b.send(f'seat {side}')
    time.sleep(.2)
    roles = b.wait()['role']
    assert roles in ([side,0],[0,side]), roles
    if roles[1]:
        b.send('seat 0')
        a.wait(role=[0,0])
        a.send(f'seat {side}')
    b.send(f'seat {3-side}')
    for c in [a,b]:
        c.wait(role=[side,3-side])
    a.send('ready')
    a.send('ready')
    b.wait(flags=[True,False])
    b.send('click 准备')
    for c in (a, b):
        started = c.wait(state=4, seconds=0)
        assert started['countdown_trace'] == [3, 2, 1], (c.path.name, side, started)
        print('COUNTDOWN', c.path.name, 'host', a.path.name, 'side', side, started['countdown_trace'])
    before = a.wait()['angle'], b.wait()['angle']
    a.send('rotate')
    time.sleep(.15)
    after = a.wait()["angle"], b.wait()["angle"]
    assert after[0] != before[0] and after[1] == before[1], (before, after)
    assert a.wait()['authority'] and not b.wait()['authority']
    run_id = a.wait()['run_id']
    assert run_id and b.wait()['run_id'] == run_id
    legs = [a,b] if side == 1 else [b,a]
    for n,player in enumerate(legs,1):
        for c in [a,b]:
            c.wait(active=-1, next=n-1)
        player.send('key 1')
        for c in [a,b]:
            c.wait(count=n,side=side if player==a else 3-side,down=[player==a,player==b])
        time.sleep(.42)
        player.send('blur' if side == 1 else 'key 0')
        for c in [a,b]:
            c.wait(down=[False,False])
    if not args.phase_only:
        # Stop before the relay warning while preserving the 850 ms phase probe.
        for c in (a, b):
            c.send('brake 1')
    check_phase(a, b, side, args.phase_trace)
    if args.phase_only:
        a.send('leave')
        a.wait(state=0)
        b.wait(state=0)
        # A mid-ride host disconnect preserves the guest's reconnect ticket.
        # End that session explicitly before joining a new room at the same IP.
        b.send('leave')
        b.wait(state=0)
        return
    for c in [a,b]:
        r = c.wait(valid=[1,1])
        assert r['meters'] > .5, r
    assert abs(a.wait()['meters']-b.wait()['meters']) < .6
    if args.capture_dir:
        for player in [a,b]:
            player.send('capture')
            player.wait()
            dst = args.capture_dir / f'{a.path.name}-side{side}-{player.path.name}.png'
            shutil.copyfile(player.path/'ride.png', dst)
    # Isolate the straight-line timing replay from warm-up coasting. Otherwise
    # a slower machine can cross the missed-gate boundary before the last edge.
    for c in (a, b):
        c.wait(attempt=1, braking=2, stopped=True, count=2)
    for c in (a, b):
        c.send('brake 0')
    for c in (a, b):
        c.wait(attempt=1, braking=0, down=[False, False])
    start = int(a.wait()['stamp']) + 300
    for c in [a,b]:
        c.send(f'timed {start}')
    for c in [a,b]:
        c.wait(attempt=1, count=10, down=[False,False])
    time.sleep(.45)
    left,right = a.wait(),b.wait()
    assert left['valid']==right['valid'] and max(left['valid'])<=5 and min(left['valid'])>1
    print('FAIR',a.path.name,side,'valid_with_warmup',left['valid'],right['valid'],'RTT_ms',left['rtt'],right['rtt'])
    if args.finish and side == (1 if a.path.name == 'one' else 2):
        a.send('reset')
        for c in [a,b]:
            c.wait(attempt=1, votes=1)
        b.send('reset')
        for c in [a,b]:
            c.wait(attempt=2, votes=0, count=0)
        b.send('stale')
        b.wait()
        time.sleep(.3)
        for c in [a,b]:
            c.wait(attempt=2, count=0, down=[False,False], valid=[0,0])
        print('PASS joint reset and stale guest packet', a.path.name)
        for c in [a,b]:
            c.send('drive')
        if args.capture_dir:
            b.wait(timeout=25, gate=5)
            b.send('capture')
            b.wait()
            shutil.copyfile(b.path/'ride.png', args.capture_dir / f'{a.path.name}-turn.png')
        for cp in range(1,5):
            for c in [a,b]:
                s = c.wait(timeout=45, cp=cp)
                print('CP', cp, c.path.name, 'attempt', s['attempt'], 'gate', s['gate'], 'falls', s['falls'])
            if cp == 3:
                for c in [a,b]:
                    c.wait(cp=3,attempt=3,falls=1,wet=True)
        runs = [c.wait(done=True) for c in [a,b]]
        for c,s in zip([a,b],runs):
            print('FINISH', c.path.name, {k:s[k] for k in ('cp','attempt','falls','gate','wet','jumps','valid','events')})
            assert s['gate']==24 and s['landed'] and s['jumps']>=1 and s['wet'] and s['falls']==1
            assert s['attempt']==3 and s['cp']==4 and min(s['valid'])>1
        assert runs[0]['valid']==runs[1]['valid']
        a.send('finish_again')
        a.wait(settled=1)
        time.sleep(.2)
        b.wait(settled=1)
        print('PASS exactly one settlement', a.path.name)
        host, guest = archive_pair(a,b,run_id)
        assert host['retries'] == 2 and host['falls'] == 1 and host['seat'] == side
    if a.path.name=='one' and side==2:
        # Start the outage from rest so coasting past the missed-gate boundary
        # cannot introduce an unrelated respawn during the silence interval.
        for c in [a,b]:
            c.send('reset')
        for c in [a,b]:
            c.wait(attempt=2, count=0, valid=[0,0])
        b.send('key 1')
        b.wait(local=True)
        a.wait(down=[False,True])
        b.send('mute 1')
        a.wait(timeout=1.3, state=4, down=[False,False])
        for c in [a,b]:
            c.wait(state=2, paused=True, flags=[False,False])
        b.send('mute 0')
        b.send('drop')
        b.wait(state=0)
        old = a.wait(guest=0,state=2,paused=True)
        outsider = Client(a.path.parent, 'outsider')
        try:
            outsider.send('join 127.0.0.1')
            assert '满' in outsider.wait(state=0)['notice']
        finally:
            assert outsider.close()
        b.send('config road')
        b.send('retry')
        assert '配置不一致' in b.wait(state=0)['notice']
        a.wait(guest=0, state=2, paused=True, role=[2,1])
        b.send('config restore')
        b.send('retry')
        new = b.wait(state=2,paused=True,role=[2,1],attempt=2)
        assert old['valid']==new['valid'] and old['cp']==new['cp'] and old['meters']==new['meters']
        b.send('seat 2')
        b.send('reset')
        b.wait(role=[2,1], votes=0, paused=True)
        for c in (a, b):
            c.send('ready')
        b.wait(state=3, attempt=2, valid=old['valid'], cp=old['cp'])
        b.send('drop')
        b.wait(state=0)
        a.wait(guest=0, state=2, paused=True, seconds=0, flags=[False, False])
        b.send('retry')
        b.wait(state=2, attempt=2, valid=old['valid'], cp=old['cp'])
        for c in (a, b):
            c.send('ready')
        for c in [a,b]:
            c.wait(state=4,attempt=3,role=[2,1],down=[False,False],local=False)
        b.send('stale')
        time.sleep(.15)
        for c in (a, b):
            c.wait(state=4, attempt=3, count=0, down=[False,False], votes=0)
        a.send('leave')
        a.wait(state=0)
        b.wait(state=0)
        for c in [a,b]:
            progress = json.loads((c.path/'progress.json').read_text())
            assert progress['attempt']==3
        print('PASS unload, pause, reconnect, roles, full state, ready again, saved progress')
        return
    if a.path.name == 'two' and side == 1:
        b.send('escape')
        b.wait(state=4)
        time.sleep(.15)
        b.wait(state=4)
        b.send('escape')
    else:
        b.send('click 离开房间')
    b.wait(state=0)
    a.wait(guest=0,state=2,count=0)
    a.send('leave')
    a.wait(state=0)
    print('PASS', a.path.name, 'host side',side,'countdown, collision, independent camera, pedals, reset')


def practice(player):
    def capture(name):
        if args.capture_dir:
            time.sleep(.3)
            player.send('capture')
            player.wait()
            shutil.copyfile(player.path/'ride.png', args.capture_dir / f'practice-{name}.png')

    capture('home')
    player.send('click 单人练习')
    player.wait(state=2, role=[1,2], guest=0)
    player.send('click AI')
    player.wait(role=[2,1], flags=[False,True])
    capture('lobby')
    player.send('click 开始练习')
    player.wait(state=4, authority=True, guest=0, next=1, valid=[1,0])
    capture('ride')
    player.send('key 1')
    player.wait(valid=[1,1])
    player.send('key 0')
    player.wait(valid=[2,1])
    player.send('brake 1')
    player.wait(braking=2)
    player.send('reset')
    player.wait(attempt=2, votes=0, braking=0)
    player.send('blur')
    player.wait(state=2, paused=True, down=[False,False])
    capture('pause')
    player.send('click 继续练习')
    player.wait(state=4, paused=False, attempt=3, role=[2,1])
    player.send('click 退出练习')
    player.wait(state=0, role=[0,0], authority=False)
    player.send('click 单人练习')
    player.wait(state=2, drill=0)
    player.send('click ‹')
    player.wait(drill=4)
    player.send('click ›')
    player.wait(drill=0)
    player.send('click ›')
    player.wait(drill=1)
    capture('drill')
    player.send('click 开始练习')
    player.wait(state=4, role=[1,2])
    for n in (1,2):
        player.send('key 1')
        player.wait(valid=[n,n])
        player.send('key 0')
        player.wait(active=-1, next=0)
    player.wait(done=True, passed=True, settled=1)
    capture('complete')
    player.send('click 再练一次')
    player.wait(state=2, drill=1, settled=0)
    capture('personal-best')
    records = json.loads((player.path/'practice-v1.json').read_text(encoding='utf-8'))
    row, = records['records'].values()
    assert row['best'] == row['first'] == row['last'] > 0 and row['wins'] == 1, row
    player.send('click 退出练习')
    player.wait(state=0, drill=0, authority=False)
    print('PASS drill selector, relay, single result, retry, personal best')
    assert not (player.path/'progress.json').exists()
    print('PASS practice, swap, AI relay, brakes, vote, pause, resume, separate progress')


def expiry(a, b):
    a.send('host')
    a.wait(state=2)
    b.send('join 127.0.0.1')
    b.wait(state=2)
    for side, player in enumerate((a, b), 1):
        player.send(f'seat {side}')
    for player in (a, b):
        player.wait(role=[1, 2])
        player.send('ready')
    b.wait(state=4, attempt=1)
    b.send('drop')
    b.wait(state=0)
    a.wait(state=2, paused=True, guest=0)
    start = time.monotonic()
    a.wait(timeout=35, state=2, guest=0, paused=False, role=[0, 0], authority=False)
    elapsed = time.monotonic()-start
    assert 29 <= elapsed <= 32, elapsed
    b.send('retry')
    assert '失效' in b.wait(state=0)['notice']
    b.send('join 127.0.0.1')
    b.wait(state=2, role=[0,0], attempt=0)
    a.send('leave')
    b.wait(state=0)
    print('PASS seat expired after', round(elapsed, 3), 's, stale ticket rejected, fresh join')


def gate_trace(player):
    trace = {}
    for row in (player.path / 'godot.log').read_text(encoding='utf-8', errors='replace').splitlines():
        if row.startswith('TIMBER '):
            attempt, tick, phase, shown = map(int, row.split()[1:])
            assert phase == shown, (player.path.name, row)
            trace[attempt, tick] = phase
    return trace


def check_gate_pair(a, b):
    # Release builds buffer logs. Read complete records only after both clients exit.
    host, guest = gate_trace(a), gate_trace(b)
    common = host.keys() & guest.keys()
    assert len(common) >= 120, (len(host), len(guest), len(common))
    assert all(host[k] == guest[k] for k in common)
    phases = [host[k] for k in common]
    assert min(phases) < 300 and max(phases) >= 600
    print('PASS gate signals on shared ticks', len(common))


def mountain(a, b):
    forest = args.route in ('forest', 'forest-jump')
    branch = 'jump' if args.route == 'forest-jump' else 'creek'
    path = (['camp', 'rise', 'bends', 'logs', 'gate', branch, 'summit'] if forest
            else ['approach', args.route, 'runout'])
    a.send('host')
    a.wait(state=2)
    b.send('join 127.0.0.1')
    b.wait(state=2)
    for side, player in enumerate((a,b), 1):
        player.send(f'seat {side}')
    for player in (a,b):
        player.wait(role=[1,2])
        player.send('ready')
    for player in (a,b):
        player.wait(state=4, attempt=1)
        player.send('drive')
    run_id = a.wait()['run_id']
    assert run_id and b.wait()['run_id'] == run_id
    for player in (a,b):
        player.wait(timeout=25, cp=1, branch=path[:2])
        player.send('reset')
    for player in (a,b):
        player.wait(attempt=2, cp=1, branch=path[:2])
    b.send('drop')
    b.wait(state=0)
    a.wait(paused=True,guest=0)
    b.send('retry')
    b.wait(paused=True,cp=1,branch=path[:2])
    for player in (a,b):
        player.send('ready')
    for player in (a,b):
        player.wait(state=4,attempt=3,cp=1)
        player.send('drive')
    for player in (a,b):
        player.wait(timeout=300 if forest else 35, done=True, settled=1, cp=len(path)-1,
                    attempt=3, branch=path)
    a.send('finish_again')
    time.sleep(.2)
    for player in (a,b):
        player.wait(settled=1)
    if forest and branch == 'jump':
        for player in (a, b):
            assert player.wait(done=True)['jumps'] > 0
    ends = [player.wait(done=True)['experience'] for player in (a,b)]
    assert ends[0] == ends[1] and len(ends[0]) == len(path)+1, ends
    assert ends[0][0] == ends[0][-1] and all(x < y for x,y in zip(ends[0][1:],ends[0][2:])), ends
    print('PASS native route',args.route,'reset, rejoin, checkpoints, single finish, synchronized splits',ends[0])
    host, guest = archive_pair(a,b,run_id)
    assert host['retries'] == 1 and host['tick'] == ends[0][0] and host['splits'] == ends[0][1:]
    rematch(a,b,4)


def rematch(a,b,attempt):
    initial = a.wait()['run_id']
    a.send('rematch')
    for player in (a,b):
        player.wait(done=True, flags=[True,False])
    a.send('rematch')
    b.wait(done=True, flags=[False,False])
    b.send('rematch')
    a.wait(done=True, flags=[False,True])
    a.send('rematch')
    for player in (a,b):
        player.wait(state=3, role=[1,2])
    for player in (a,b):
        state = player.wait(state=4, attempt=attempt, cp=0, done=False)
        assert state['experience'][0] < 180, state
        assert initial and state['run_id'] and state['run_id'] != initial and state['ride_status'] == 'active'
    assert a.wait()['run_id'] == b.wait()['run_id']
    print('PASS two-party rematch, same seats, new timer')


def experience_only(a,b):
    a.send('host')
    a.wait(state=2)
    b.send('join 127.0.0.1')
    b.wait(state=2)
    for side, player in enumerate((a,b),1):
        player.send(f'seat {side}')
    for player in (a,b):
        player.wait(role=[1,2])
        player.send('ready')
    # The start snapshot already occupies tick 0. Injecting a finish before
    # physics advances would give playback a duplicate tick on the guest.
    for player in (a,b):
        player.wait(state=4, attempt=1, min_tick=1)
    a.send('test_finish')
    for player in (a,b):
        state = player.wait(done=True,settled=1)
        assert state['experience'] == [600,600], state
    a.send('finish_again')
    time.sleep(.2)
    for player in (a,b):
        player.wait(done=True,settled=1)
        rows = json.loads((player.path/'course-results-v1.json').read_text(encoding='utf-8'))['records']
        assert len(rows)==1 and list(rows.values())[0]['best']==600 and list(rows.values())[0]['wins']==1, rows
    archive_pair(a,b,a.wait()['run_id'])
    rematch(a,b,2)
    print('PASS actual ENet finish, local records and replay with terminal fixture')


def relay_pair(host, guest):
    # Host is already in a fresh lobby. The remote player must rescue the bike.
    guest.send('join 127.0.0.1')
    guest.wait(state=2)
    pair = host, guest
    for side, player in enumerate(pair, 1):
        player.send(f'seat {side}')
    for player in pair:
        player.wait(role=[1, 2])
        player.send('ready')
    for player in pair:
        player.wait(state=4, attempt=1, relay=-1)
    host.send('key 1')
    for player in pair:
        warning = player.wait(danger=True, next=1, valid=[1, 0])
        assert 90 <= warning['relay'] < 132, warning
    guest.send('key 1')
    for player in pair:
        player.wait(attempt=1, valid=[1, 1], danger=False, falls=0)
    for player in pair:
        player.wait(danger=True, next=0, valid=[1, 1])
    for player in pair:
        player.wait(attempt=2, reason='relay', falls=1, valid=[0, 0], relay=-1, settled=0)
        player.send('key 0')
    for player in pair:
        ride = player.wait()['ride']
        assert ride['rescues'] == [0,1] and ride['retries'] == ride['falls'] == 1, ride
    print('PASS ENet relay warning, guest rescue, held keys, shared fall and reset')


def test_foundation_pair(host, guest):
    assert hasattr(compare_pair, 'assert_foundation_pair'), 'missing assert_foundation_pair'
    changed = dict(guest, retries=guest['retries'] + 1)
    try:
        compare_pair.assert_foundation_pair(host, changed)
    except ValueError as error:
        assert 'retries' in str(error), error
    else:
        raise AssertionError('forged guest retries accepted')
    compare_pair.assert_foundation_pair(host, guest)
    assert host['rescues'] == guest['rescues'] == [0,1]
    assert host['retries'] == guest['retries'] == host['falls'] == guest['falls'] == 1
    assert host['finishes'] == guest['finishes'] == 1
    assert host['personal']['rescues'] == 0 and guest['personal']['rescues'] == 1


def foundation_only(a,b):
    pair = a,b
    a.send('host')
    a.wait(state=2)
    b.send('join 127.0.0.1')
    b.wait(state=2)
    for side, player in enumerate(pair, 1):
        player.send(f'seat {side}')
    for player in pair:
        player.wait(role=[1,2])
        player.send('ready')
    for player in pair:
        player.wait(state=4, attempt=1, min_tick=1)
    first = b.wait()['ride']
    assert first.get('run_id'), ('missing authoritative ride statistics', first)
    assert a.wait()['ride']['run_id'] == first['run_id']
    a.send('skip_batches')
    a.wait()
    a.send('key 1')
    a.wait(valid=[1,0])
    a.send('key 0')
    b.wait(missing=True, track_gap=True, min_tick=54)
    issued = a.wait()['ride']
    assert issued['seq'] > 1 and issued['valid'] == [1,0], issued
    b.wait(accepted=issued['seq'], confirmed_seq=issued['seq'], row_gap=False)
    print('PASS ordinary update before disconnect', issued['seq'])
    b.wait(danger=True, next=1, valid=[1,0])
    b.send('key 1')
    a.wait(valid=[1,1], down=[False,True])
    b.send('drop')
    b.wait(state=0)
    frozen = a.wait(guest=0,state=2,paused=True)['ride']
    assert frozen['valid'] == [1,1] and frozen['best'] == 2 and frozen['rescues'] == [0,1], frozen
    b.send('retry')
    state = b.wait(state=2,paused=True,attempt=1,ride=frozen)
    assert state['accepted'] == frozen['seq'] and not state['row_gap'], state
    print('PASS skipped batch, sparse trace and resume', frozen)
    for player in pair:
        player.send('ready')
    for player in pair:
        player.wait(state=4,attempt=2,min_tick=2)
    for player in pair:
        player.wait(attempt=3, reason='relay', falls=1, valid=[0,0], relay=-1, settled=0)
    for player in pair:
        player.wait(attempt=3, min_tick=2)
    a.send('test_finish')
    terminal = a.wait(done=True,closed=1)['ride']
    assert terminal['run_id'] == first['run_id'] and terminal['status'] == 'finished', terminal
    b.wait(done=True,ride=terminal,closed=1,accepted=terminal['seq'],row_gap=False)
    a.send('finish_again')
    a.wait(settled=1)
    host, guest = archive_pair(a,b,first['run_id'])
    test_foundation_pair(host, guest)
    assert guest['track_gaps'] > 0
    rematch(a,b,4)
    second = a.wait()['ride']
    assert second['run_id'] != first['run_id']
    a.send('old_ride')
    a.wait()
    time.sleep(.2)
    for player in pair:
        state = player.wait(closed=1,settled=1)
        assert state['ride']['run_id'] == second['run_id'] and state['ride']['valid'] == [0,0], state
    # The host keeps two session settlements. The rejoined guest starts
    # counting again from zero. The observer must report one on each side.
    b.send('drop')
    b.wait(state=0)
    a.wait(guest=0, state=2, paused=True)
    b.send('retry')
    b.wait(state=2, paused=True, run_id=second['run_id'])
    for player in pair:
        player.send('ready')
    for player in pair:
        player.wait(state=4, attempt=5, min_tick=3, run_id=second['run_id'])
    a.send('test_finish')
    replay, _ = archive_pair(a, b, second['run_id'], host_settlements=2)
    assert replay['rescues'] == [0,0] and replay['retries'] == 0
    print('PASS rematch rejoin', replay['run_id'])
    print('PASS foundation sync', terminal)


def suite(a,b,c=None):
    if args.foundation_only:
        foundation_only(a,b)
        return
    if args.mailbox_only:
        b.send('repeat')
        b.send('leave')
        b.wait(state=0)
        # Fault injection: expose the file before its contents are readable.
        path = b.path / f'{b.n}.cmd'
        path.touch()
        b.wait(state=0, min_deferred_reads=1)
        path.write_text('host', encoding='utf-8')
        b.n += 1
        b.wait(state=2, command='host')
        relay_pair(b, a)
        print('PASS delayed mailbox command, host and guest joined')
        return
    if args.experience_only:
        experience_only(a,b)
        return
    if args.route:
        mountain(a,b)
        return
    if args.recovery_only:
        expiry(a,b)
        return
    if args.phase_only:
        for host, guest in ((a, b), (b, a)):
            for side in (1, 2):
                lap(host, guest, side)
        return
    practice(a)
    a.send('host')
    a.wait(state=2)
    c.send('bad')
    c.send('join 127.0.0.1')
    assert '版本' in c.wait(state=0)['notice']
    for config in ('road', 'power'):
        b.send('config ' + config)
        b.send('join 127.0.0.1')
        assert '配置不一致' in b.wait(state=0)['notice']
        a.wait(guest=0, authority=False)
        b.send('config restore')
        b.wait()
    b.send('join 127.0.0.1')
    b.wait(state=2)
    b.send('seat 2')
    a.wait(role=[0, 2])
    a.send('assist 1')
    b.wait(assist=1)
    b.send('ready')
    a.wait(flags=[False, True])
    a.send('assist 2')
    b.wait(assist=2, flags=[False, False])
    b.send('config power')
    b.send('ready')
    assert '配置不一致' in b.wait(state=0)['notice']
    a.wait(guest=0, authority=False)
    b.send('config restore')
    b.wait()
    print('PASS config: reject course, force, changed lobby, reset ready on assist')
    times,nodes = [],[]
    for i in range(args.cycles):
        b.send('join 127.0.0.1')
        state = b.wait(state=2)
        times.append(state['ms'])
        nodes.append(state['nodes'])
        assert state['guest']
        if i == 0:
            # Host and guest already occupy the two available seats.
            fourth = Client(a.path.parent, 'spare')
            try:
                fourth.send('join 127.0.0.1')
                assert '满' in fourth.wait(state=0)['notice']
            finally:
                assert fourth.close()
        b.send('leave')
        b.wait(state=0)
        a.wait(guest=0)
    print('PASS version, full, cycles',len(times),'join_ms',times,'median',statistics.median(times),'nodes',nodes)
    a.send('leave')
    a.wait(state=0)
    for host,guest in ((a,b),(b,a)):
        for side in (1,2):
            lap(host,guest,side)
    b.send('join invalid')
    assert 'IPv4' in b.wait(state=0)['notice']
    b.send('repeat')
    b.wait(state=1)
    timeout_hint = b.wait(state=0)['notice']
    assert '超时' in timeout_hint and 'UDP' in timeout_hint and '两端协议均为 1009' in timeout_hint, timeout_hint
    a.send('host')
    a.wait(state=2)
    b.send('retry')
    b.wait(state=2)
    a.send('leave')
    assert '房主' in b.wait(state=0)['notice']
    b.send('repeat')
    b.send('leave')
    b.wait(state=0)
    b.send('host')
    b.wait(state=2)
    print('PASS invalid address, timeout, retry, host exit, cancellation, repeated input, focus loss')
    relay_pair(b, a)


with tempfile.TemporaryDirectory() as root:
    clients = []
    try:
        for name in (['one','two'] if args.foundation_only else ['one','two','wrong']):
            clients.append(Client(root,name))
        suite(*clients)
    except Exception:
        for client in clients:
            print((client.path/'godot.log').read_text(encoding='utf-8',errors='replace')[-1300:])
        raise
    finally:
        results = [client.close() for client in clients]
        if not all(results):
            raise RuntimeError('Native clients logged errors or failed to exit')
    if not args.experience_only and args.route in ('forest', 'forest-jump'):
        check_gate_pair(clients[0], clients[1])
    if args.pair_dir:
        check_observations()
