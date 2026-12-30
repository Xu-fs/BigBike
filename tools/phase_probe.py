"""Compare crank telemetry from two native clients. Replay JSONL offline for controls."""
import argparse
import json
from pathlib import Path
import statistics
import time


def phase_matches(x, y):
    return abs(x-y) < .02 and x > 1.0


def aligned(pair):
    x, y = pair
    return (x['attempt'] == y['attempt'] == 1
            and all(r['active'] == -1 and r['rpm'] == 0 for r in pair)
            and abs(x['source']-y['source']) < 1e-5
            and phase_matches(x['phase'], y['phase'])
            and phase_matches(x['raw'], y['raw']))


def settled(pair):
    return aligned(pair) and all(abs(r['raw']-r['source']) < .01 for r in pair)


def check_phase(a, b, side, trace_file):
    # Preserve the original 850 ms checkpoint. Earlier samples explain a
    # failure, never replace the verdict with a later, more favourable pair.
    start = time.monotonic()
    trace = []

    def sample():
        pair = []
        for client in (a, b):
            state = client.wait(timeout=1)
            point = {k: state[k] for k in ('attempt', 'tick', 'stamp', 'host_ms', 'cursor',
                     'delay_ms', 'buffer_ms', 'active', 'rpm', 'source', 'phase', 'raw')}
            point['read_ms'] = round(1000 * (time.monotonic()-start), 2)
            pair.append(point)
        trace.append(pair)
        return pair

    while time.monotonic() < start + .83:
        sample()
        time.sleep(.015)
    time.sleep(max(0, start + .85 - time.monotonic()))
    pair = sample()
    phase_a, phase_b = (r['phase'] for r in pair)
    ok = aligned(pair)
    checkpoint = len(trace)-1
    if not ok:
        # Only collect the tail for diagnosis. Fail even if the issue clears.
        for _ in range(12):
            time.sleep(.02)
            sample()
    convergence = next((max(p['read_ms'] for p in row) for row in trace if settled(row)), None)
    host_ticks = {p['tick']:p for p,_ in trace}
    guest_ticks = {q['tick']:q for _,q in trace}
    matched = [(host_ticks[k], guest_ticks[k]) for k in host_ticks.keys() & guest_ticks.keys()]
    same_tick = max((abs(p['source']-q['source']) for p,q in matched), default=None)
    print('PHASE', a.path.name, side, 'checkpoint', phase_a, phase_b,
          'converged_ms', convergence, 'shared_ticks', len(matched), 'source_error', same_tick)
    if trace_file:
        with trace_file.open('a', encoding='utf-8') as stream:
            print(json.dumps(dict(host=a.path.name, side=side, checkpoint=checkpoint,
                                  convergence=convergence, trace=trace)), file=stream)
    if not ok or (same_tick is not None and same_tick >= 1e-5):
        print('PHASE failure', json.dumps(trace[max(0,checkpoint-10):]))
    assert abs(phase_a-phase_b) < .02 and phase_a > 1.0, (phase_a,phase_b)
    assert ok and (same_tick is None or same_tick < 1e-5), pair


def analyze(path):
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
    if not rows:
        raise ValueError("No paired samples")
    times, gaps, shifted = [], [], []
    controls = 0
    failures = 0
    for row in rows:
        trace = row['trace']
        a, b = trace[row['checkpoint']]
        failures += int(not aligned((a, b)))
        gaps.append(abs(a['raw']-b['raw']))
        if row['convergence'] is not None:
            times.append(row['convergence'])
        # Compare against an older guest observation without touching live input.
        earlier = min((y for _, y in trace), key=lambda y: abs(y['host_ms']-(a['host_ms']-100)))
        shifted.append(abs(a['raw']-earlier['raw']))
        biased_trace = [(x, dict(y, phase=y['phase']+.07, raw=y['raw']+.07)) for x, y in trace]
        if aligned((a, b)):
            controls += 1
            if aligned(biased_trace[row['checkpoint']]):
                raise AssertionError("Persistent 0.07 rad bias was accepted")
    print(path.name, 'samples', len(rows), 'failed', failures,
          'max_raw_gap', round(max(gaps), 6), '100ms_skew_max', round(max(shifted), 6),
          'convergence_ms_median', statistics.median(times) if times else None,
          'convergence_ms_max', max(times, default=None), 'bias_rejected', controls)
    return failures


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('trace', nargs='+', type=Path)
    raise SystemExit(int(sum(analyze(path) for path in parser.parse_args().trace) > 0))
