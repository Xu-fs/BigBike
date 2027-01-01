"""Start one interactive Forest Bridge observation with isolated records and filtered logs."""
import argparse
import os
from pathlib import Path
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app', required=True, type=Path)
    parser.add_argument('--project', type=Path, help='Omit when launching an exported client')
    parser.add_argument('--out', type=Path, required=True, help='New local directory for one run')
    parser.add_argument('--network', choices=('mobile','wifi','wired','lan'), required=True)
    parser.add_argument('--host', help='Trusted test DNS name, without a port')
    parser.add_argument('--port', type=int, default=27432)
    parser.add_argument('--ca', type=Path)
    args = parser.parse_args()
    env = dict(os.environ)
    for key in ('BB_ROOM_HOST','BB_ROOM_CA','BB_DIRECTORY_PORT'):
        env.pop(key, None)
    if args.network == 'lan':
        if args.host or args.ca:
            parser.error('LAN must use direct join without private room options')
    else:
        if not (args.host and args.ca and args.ca.is_file() and 1024 <= args.port <= 65535):
            parser.error('Provide --host, --ca and an unprivileged directory port')
        env.update(BB_ROOM_HOST=args.host, BB_ROOM_CA=str(args.ca.resolve()), BB_DIRECTORY_PORT=str(args.port))
    out = args.out.resolve()
    cmd = [args.app.resolve(strict=True), '--log-file', out/'local.log']
    if args.project:
        cmd.extend(['--path', args.project.resolve(strict=True)])
    cmd.extend(['res://levels/forest_bridge/forest_bridge.tscn','--','--bb-observe','--bb-field'])
    out.mkdir(parents=True, mode=0o700)
    env.update(BB_QA_DIR=str(out), BB_FIELD_NETWORK=args.network)
    process = subprocess.run(cmd, env=env)
    with (out/'local.log').open(encoding='utf-8', errors='replace') as log:
        rows = [line for line in log if line.startswith('BB_PAIR ')]
    if not rows:
        raise SystemExit('No ride samples. Check the local log and launch a new observation.')
    (out/'pair.log').write_text(''.join(rows), encoding='utf-8')
    print('Filtered ride samples:', len(rows), out/'pair.log')
    return process.returncode


if __name__ == '__main__':
    raise SystemExit(main())
