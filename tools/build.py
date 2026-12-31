"""Build both desktop clients from an isolated copy of the same source tree."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ENGINE = '4.5.1.stable.official.f62fdbde1'
TEMPLATES = '4.5.1.stable'


def locate():
    sdk = ROOT / '.tools'
    local = sdk / 'Godot.app/Contents/MacOS/Godot'
    binary = os.getenv('GODOT') or (local if local.is_file() else shutil.which('godot'))
    if not binary:
        sys.exit('Set GODOT to the Godot 4.5.1 Standard executable.')
    exe = Path(binary).resolve(strict=True)
    version = subprocess.check_output([exe, '--version'], text=True).strip()
    if version != ENGINE:
        sys.exit(f'Expected {ENGINE}, found {version}')
    home = exe.parents[3] if sys.platform == 'darwin' and exe.parent.name == 'MacOS' else exe.parent
    if (home / '_sc_').exists() or (home / '._sc_').exists():
        data = home / 'editor_data'
    elif sys.platform == 'darwin':
        data = Path.home() / 'Library/Application Support/Godot'
    elif sys.platform == 'win32':
        data = Path(os.environ['APPDATA']) / 'Godot'
    else:
        data = Path(os.getenv('XDG_DATA_HOME', Path.home()/'.local/share')) / 'godot'
    return exe, data / 'export_templates' / TEMPLATES


def run(cmd, log):
    print('>', *cmd, flush=True)
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log.write_bytes(result.stdout)
    if result.returncode or b'ERROR:' in result.stdout:
        sys.exit(result.stdout.decode('utf-8', errors='replace')[-4000:] + f'\nSee {log}')


def check_server(exe, dest):
    # A successful export alone does not prove that script preloads were packed.
    import socket
    with tempfile.TemporaryDirectory(dir=dest) as folder:
        runtime = Path(folder).resolve()
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind(('127.0.0.1', 0))
            port = sock.getsockname()[1]
        (runtime/'stop').touch()
        log = dest/'pack-boot.log'
        result = subprocess.run([exe, '--headless', '--main-pack', dest/'BigBikeServer.pck',
                                 '--log-file', log, '--quit-after', '60'], cwd=runtime,
                                env=dict(os.environ, BB_SERVER_DIR=str(runtime), BB_SERVER_PORT=str(port)),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20)
        if (result.returncode or b'ERROR:' in result.stdout or b'BB_SERVER ready' not in result.stdout
                or b'BB_SERVER stopped' not in result.stdout):
            sys.exit(f'Server pack did not boot cleanly. See {log}')
        health = json.loads((runtime/'health.json').read_text(encoding='utf-8'))
        if health['alive'] or health['port'] != port:
            sys.exit('Server pack did not shut down correctly')


def build(args):
    if not re.fullmatch(r'[0-9A-Za-z][0-9A-Za-z._-]{0,47}', args.version):
        sys.exit('Invalid build number')
    exe, templates = locate()
    targets = ['windows', 'macos'] if args.target == 'both' else [args.target]
    for target in targets:
        if target == 'linux':
            continue
        required = 'macos.zip' if target == 'macos' else f'windows_{args.mode.lower()}_x86_64.exe'
        if not (templates / required).is_file():
            sys.exit(f'Missing {templates / required}')
    out = Path(os.getenv('BB_OUT', ROOT / 'builds')).resolve() / args.version / args.mode
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out, prefix='stage-') as tmp:
        src = Path(tmp) / 'native'
        shutil.copytree(ROOT / 'native', src, ignore=shutil.ignore_patterns('.godot', '*.log', '.DS_Store'))
        info = src / 'build_info.gd'
        content = info.read_text(encoding='utf-8')
        protocol = int(re.search(r'const PROTOCOL := (\d+)', content)[1])
        # Keep LF even when the host's text writer defaults to CRLF.
        info.write_bytes(content.replace('"dev"', json.dumps(args.version)).encode('utf-8'))
        digest = hashlib.sha256()
        for f in sorted(src.rglob('*'), key=lambda p: p.as_posix()):
            if f.is_file():
                digest.update(f.relative_to(src).as_posix().encode() + b'\0')
                digest.update(hashlib.sha256(f.read_bytes()).digest())
        if args.target == 'linux':
            # Only the isolated server project changes its entry point.
            project = src/'project.godot'
            project.write_text(project.read_text(encoding='utf-8').replace(
                'res://main.tscn', 'res://server/forest_server.tscn').replace(
                'config/icon="res://icon.svg"', ''), encoding='utf-8')
            entry = 'linux_' + args.mode.lower() + '.x86_64'
            if not (templates/entry).is_file():
                # The developer SDK may have installed only the desktop templates.
                bundle = ROOT/'.tools/templates.tpz'
                if not bundle.is_file():
                    sys.exit(f'Missing {templates / entry}')
                with bundle.open('rb') as stream:
                    digest_tpz = hashlib.sha256()
                    for block in iter(lambda: stream.read(1024*1024), b''):
                        digest_tpz.update(block)
                    if digest_tpz.hexdigest() != '1998af37f1387684e2c211cdb483daf492fc64dc6b12096bddcdca25b6910c86':
                        sys.exit('Unexpected Godot 4.5.1 template archive')
                    template = Path(tmp)/entry
                    with zipfile.ZipFile(stream) as archive:
                        template.write_bytes(archive.read('templates/'+entry))
                with (src/'export_presets.cfg').open('a', encoding='utf-8') as preset:
                    preset.write(f'custom_template/{args.mode.lower()}={json.dumps(template.as_posix())}\n')
        base = [exe, '--headless', '--path', src]
        run([*base, '--import'], out / 'import.log')
        for target in targets:
            dest = out / target
            dest.mkdir(exist_ok=True)
            windows = target == 'windows'
            preset = 'Windows Desktop' if windows else 'macOS'
            name = 'BigBike.exe' if windows else ('BigBike.zip' if sys.platform == 'win32' else 'BigBike.app')
            if target == 'linux':
                preset, name = 'Linux Server', 'BigBikeServer.x86_64'
            run([*base, '--export-' + args.mode.lower(), preset, dest / name], dest / 'export.log')
            required = [name, 'BigBike.pck'] if windows else [name]
            if target == 'linux':
                required.append('BigBikeServer.pck')
            for part in required:
                if not (dest / part).exists():
                    sys.exit(f'Missing artifact {part}')
            if target == 'linux':
                check_server(exe, dest)
                shutil.copyfile(ROOT/'tools/room_service.py', dest/'room_service.py')
                required.append('room_service.py')
            manifest = dict(build=args.version, protocol=protocol, engine=ENGINE, mode=args.mode,
                            target=preset, source_sha256=digest.hexdigest(), files=required)
            (dest / 'manifest.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf-8')
            print('OK', dest / name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('version')
    parser.add_argument('mode', choices=['Debug','Release'], default='Debug', nargs='?')
    parser.add_argument('target', choices=['windows','macos','both','linux'], default='macos' if sys.platform=='darwin' else 'windows', nargs='?')
    build(parser.parse_args())
