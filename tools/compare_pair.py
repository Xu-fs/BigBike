"""Compare one host/seat combination in two opt-in BigBike logs. Offline only."""
import argparse
import json
from math import ceil
from pathlib import Path


def read(path, is_host, seat):
    rows = []
    with path.open(encoding="utf-8", errors="replace") as log:
        for line in log:
            if line.startswith("BB_PAIR "):
                row = json.loads(line[8:])
                if row["host"] == is_host and row["seat"] == seat:
                    rows.append(row)
    if not rows:
        raise ValueError("No matching BB_PAIR samples. Check host file order, leg and --bb-observe.")
    return rows


def p95(values):
    return round(sorted(values)[ceil(.95*len(values))-1], 5) if values else None


def compare(host, guest):
    for field in ("build", "protocol", "config"):
        if len({r[field] for r in host+guest}) != 1:
            raise ValueError(f"Different {field} in logs")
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
    matches = all(last[0][k] == last[1][k] for k in fields)
    verified = (matches and all(r["done"] and r["settlements"] == 1 for r in last)
                and bool(source) and max(source) < 1e-5)
    pauses = []
    since = None
    for r in host:
        if r["paused"]:
            if since is None:
                since = r["at"]
        elif since is not None:
            pauses.append(r["at"]-since)
            since = None
    return {
        "host_os": host[0]["os"], "guest_os": guest[0]["os"], "host_seat": host[0]["seat"],
        "build": host[0]["build"], "protocol": host[0]["protocol"], "config": host[0]["config"],
        "rtt_p95_ms": [p95([r["rtt"] for r in rows if not r["paused"]]) for rows in (host,guest)],
        "shared_ticks": len(source), "max_source_gap_rad": max(source, default=None),
        "nearby_display_samples": len(screen), "display_gap_p95_rad": p95(screen),
        "pause_to_ride_ms": pauses, "miss_resets": len({r["attempt"] for r in host if r["reason"] == "miss"}),
        "final": [{k:r[k] for k in fields} for r in last], "matching_finish": verified,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", type=Path)
    parser.add_argument("guest", type=Path)
    parser.add_argument("--host-leg", choices=("left","right"), required=True)
    args = parser.parse_args()
    side = 1 if args.host_leg == "left" else 2
    try:
        result = compare(read(args.host, True, side), read(args.guest, False, 3-side))
    except (ValueError, KeyError, OSError) as error:
        parser.error(str(error))
    print(json.dumps(result, indent=2))
    raise SystemExit(int(not result["matching_finish"]))
