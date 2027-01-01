"""Compare one host/seat combination in two opt-in BigBike logs. Offline only."""
import argparse
import json
import re
from math import ceil
from pathlib import Path

TEAM = ('run_id', 'seq', 'tick', 'mm', 'valid', 'rescues', 'streak', 'best',
        'retries', 'falls', 'splits', 'status')


def assert_foundation_pair(host: dict, guest: dict, dedicated=False) -> None:
    for field in TEAM + ('config',):
        if field not in host or host[field] != guest.get(field):
            raise ValueError(f'Different or missing {field} in foundation summaries')
    if not re.fullmatch('[a-f0-9]{32}', host['run_id']) or host['status'] != 'finished':
        raise ValueError('Expected one finished run')
    if host['seat'] not in (1, 2) or guest['seat'] != 3 - host['seat']:
        raise ValueError('Seats are not complementary')
    for row, role in ((host, not dedicated), (guest, False)):
        if row['host'] is not role or row['archives'] != 1 or row['finishes'] != 1 or row['revision'] <= 0:
            raise ValueError('Expected correct role, one saved archive and one finish per participant')
        leg = row['seat'] - 1
        expected = {'ticks': row['tick'], 'mm': row['mm'], 'valid': row['valid'][leg],
                    'rescues': row['rescues'][leg]}
        if row['personal'] != expected:
            raise ValueError(f'Incorrect personal delta on seat {leg+1}')


def read_foundation(path, samples):
    starts, ends = [], []
    with path.open(encoding='utf-8', errors='replace') as log:
        for line in log:
            if line.startswith('BB_RUN '):
                starts.append(line.split(maxsplit=1)[1].strip())
            elif line.startswith('BB_FOUNDATION '):
                ends.append(json.loads(line.split(maxsplit=1)[1]))
            elif line.startswith('BB_PAIR '):
                sample = json.loads(line[8:])
                if not starts or any(sample[k] != samples[0][k] for k in ('host','seat','config')):
                    raise ValueError('Mixed or ungrouped BB_PAIR records')
    if len(ends) != 1 or starts != [ends[0]['run_id']]:
        raise ValueError(f'Expected exactly one BB_RUN and matching BB_FOUNDATION in {path}')
    if any(ends[0][k] != samples[0][k] for k in ('host','seat','config')):
        raise ValueError('Foundation identity differs from BB_PAIR')
    return ends[0]


def read(path, is_host, seat, slot=None):
    rows = []
    with path.open(encoding="utf-8-sig", errors="replace") as log:
        for line in log:
            if line.startswith("BB_PAIR "):
                row = json.loads(line[8:])
                if row["host"] == is_host and row["seat"] == seat and not row.get("trial"):
                    if slot is not None and row.get("slot") != slot:
                        continue
                    rows.append(row)
                    if slot is not None and row['done']:
                        break
    if not rows:
        raise ValueError("No matching BB_PAIR samples. Check host file order, leg and --bb-observe.")
    return rows


def p95(values):
    return round(sorted(values)[ceil(.95*len(values))-1], 5) if values else None


def compare(host, guest):
    for field in ("build", "protocol", "config"):
        if len({r[field] for r in host+guest}) != 1:
            raise ValueError(f"Different {field} in logs")
    transports = {r.get("transport","unknown") for r in host+guest}
    if len(transports) != 1:
        raise ValueError("Different transports in logs")
    # Compare source angles only at identical physics ticks within an attempt.
    # Displayed angles have different buffering and are strictly diagnostic.
    def key(r):
        return r["attempt"], r["tick"]

    ticks = {key(r): r for r in host if not r["paused"]}
    source = []
    screen = []
    index = 0
    for row in guest:
        if row["paused"]:
            continue
        same = ticks.get(key(row))
        if same:
            source.append(abs(same["source"]-row["source"]))
        while index+1 < len(host) and host[index+1]["at"] <= row["at"]:
            index += 1
        close = min(host[index:index+2], key=lambda r: abs(row["at"]-r["at"]))
        if (not close["paused"] and row["attempt"] == close["attempt"]
                and abs(row["at"]-close["at"]) <= 25):
            screen.append(abs(row["phase"]-close["phase"]))

    last = [host[-1], guest[-1]]
    fields = ("attempt", "cp", "gate", "falls", "wet", "jumps", "valid", "done", "settlements")
    dedicated = not host[0]['host'] and not guest[0]['host']
    if dedicated:
        fields += ('route', 'elapsed', 'branch')
    matches = all(last[0][k] == last[1][k] for k in fields)
    verified = (matches and all(r["done"] and r["settlements"] == 1 for r in last)
                and bool(source) and max(source) < 1e-5)
    if dedicated:
        finish = {'forest_bridge_v4': (6, 'summit'), 'mist_ridge_v1': (3, 'refuge')}
        verified = verified and all(r['branch'] and (r['cp'], r['branch'][-1]) == finish.get(r['route'])
                                    and len(r['branch']) == r['cp'] + 1 and r['elapsed'] > 0 for r in last)
    pauses = []
    since = None
    for r in host:
        if r["paused"]:
            if since is None:
                since = r["at"]
        elif since is not None:
            pauses.append(r["at"]-since)
            since = None
    result = {
        "transport": transports.pop(), "network": [r.get("network","unspecified") for r in last],
        "host_os": host[0]["os"], "guest_os": guest[0]["os"], "host_seat": host[0]["seat"],
        "build": host[0]["build"], "protocol": host[0]["protocol"], "config": host[0]["config"],
        "rtt_p95_ms": [p95([r["rtt"] for r in rows if not r["paused"]]) for rows in (host,guest)],
        "shared_ticks": len(source), "max_source_gap_rad": max(source, default=None),
        "nearby_display_samples": len(screen), "display_gap_p95_rad": p95(screen),
        "pause_to_ride_ms": pauses, "miss_resets": len({r["attempt"] for r in host if r["reason"] == "miss"}),
        "final": [{k:r[k] for k in fields} for r in last], "matching_finish": verified,
    }
    if dedicated:
        result.update(first_os=result.pop("host_os"), second_os=result.pop("guest_os"),
                      first_seat=result.pop("host_seat"), mode="two_clients")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", type=Path)
    parser.add_argument("guest", type=Path)
    parser.add_argument("--host-leg","--first-leg", choices=("left","right"), required=True)
    parser.add_argument("--dedicated", action="store_true", help="Pass first then second remote seat logs")
    parser.add_argument("--foundation", action="store_true", help="Require a single saved ride per log")
    args = parser.parse_args()
    side = 1 if args.host_leg == "left" else 2
    try:
        host = read(args.host, not args.dedicated, side, 0 if args.dedicated else None)
        guest = read(args.guest, False, 3-side, 1 if args.dedicated else None)
        result = compare(host, guest)
        if args.foundation:
            first = read_foundation(args.host, host)
            second = read_foundation(args.guest, guest)
            assert_foundation_pair(first, second, args.dedicated)
            result['foundation'] = {k: first[k] for k in TEAM}
            result['personal'] = [row['personal'] for row in (first,second)]
            result['track_gaps'] = [row['track_gaps'] for row in (first,second)]
    except (ValueError, KeyError, OSError, TypeError, IndexError) as error:
        parser.error(str(error))
    print(json.dumps(result, indent=2))
    raise SystemExit(int(not result["matching_finish"]))
