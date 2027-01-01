"""Loopback room directory. Each forest has its own Godot process and runtime folder."""
import argparse
from collections import deque
from http.server import BaseHTTPRequestHandler, HTTPServer
from logging.handlers import RotatingFileHandler
import logging
import json
import os
from pathlib import Path
import re
import secrets
import signal
import socket
import ssl
from socketserver import TCPServer
import subprocess
import tempfile
import time


class Refused(Exception):
    """Only fixed, non-sensitive error codes cross the local API."""


def select_port(ports, kind):
    for port in ports:
        with socket.socket(socket.AF_INET, kind) as sock:
            try:
                sock.bind(('127.0.0.1', port))
            except OSError:
                continue
            return sock.getsockname()[1]
    raise Refused('BUSY')


class Forest:
    def __init__(self, service):
        kind = socket.SOCK_STREAM if service.cert else socket.SOCK_DGRAM
        self.port = select_port(service.ports, kind)
        self.path = Path(tempfile.mkdtemp(prefix='forest-', dir=service.root))
        self.expires = time.monotonic() + service.ttl
        self.empty_since = time.monotonic()
        self.used = False
        self.lease = self.path/'lease'
        self.lease.touch()
        self.renew = time.monotonic() + 1
        self.process = subprocess.Popen(
            [*service.command, '--log-file', self.path/'server.log'], cwd=self.path,
            env=dict(os.environ, BB_SERVER_DIR=str(self.path), BB_SERVER_PORT=str(self.port),
                     BB_PRIVATE_ROOM='1', BB_SERVER_CERT=service.cert, BB_SERVER_KEY=service.key), stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        deadline = time.monotonic() + 6
        while time.monotonic() < deadline and self.process.poll() is None:
            if self.health():
                return
            time.sleep(.03)
        self.close()
        raise Refused('START_FAILED')

    def health(self):
        if self.process.poll() is not None:
            return None
        try:
            data = json.loads((self.path/'health.json').read_text(encoding='utf-8'))
            if data['alive'] and data['pid'] == self.process.pid and time.time()-data['updated'] < 3:
                return data
        except (OSError, ValueError, KeyError):
            pass
        return None

    def grant(self, request):
        state = self.health()
        if not state:
            raise Refused('UNAVAILABLE')
        if any(request.get(key) != state[key] for key in ('protocol', 'build', 'config')):
            raise Refused('VERSION')
        if time.monotonic() >= self.expires:
            raise Refused('EXPIRED')
        if state['paused'] or state['state'] != 2:
            raise Refused('FULL')
        # A code locates the room. A short-lived single-use grant admits a new connection.
        for slot, occupied in enumerate(state['slots']):
            if occupied:
                continue
            file = self.path/f'admit-{slot}.json'
            if file.exists() and file.stat().st_mtime + 10 > time.time():
                continue
            token = secrets.token_hex(16)
            tmp = file.with_suffix('.tmp')
            tmp.write_text(json.dumps(dict(token=token, expires=time.time()+10)), encoding='utf-8')
            tmp.replace(file)
            return dict(port=self.port, grant=token)
        raise Refused('FULL')

    def expired(self):
        state = self.health()
        if not state:
            return True
        now = time.monotonic()
        if now >= self.renew:
            self.lease.touch()
            self.renew = now+1
        if state['players'] or state['paused']:
            self.used = True
            self.empty_since = now
            return state['players'] == 1 and not state['paused'] and now >= self.expires
        return now - self.empty_since > (2 if self.used else 12) or now >= self.expires

    def close(self):
        (self.path/'stop').touch()
        try:
            self.process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.process.terminate()
            try:
                self.process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()


class Directory(HTTPServer):
    def __init__(self, port, root, command, ttl=600, capacity=4, cert='', key='', ports=(0,)):
        self.ports = ports
        self.cert, self.key = cert, key
        self.root, self.command = root, command
        self.ttl, self.capacity = ttl, capacity
        self.rooms = {}
        self.recent = deque()
        super().__init__(('127.0.0.1', port), Handler)
        self.timeout = .2
        self.stopping = False
        self.context = None
        if cert:
            self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            self.context.minimum_version = ssl.TLSVersion.TLSv1_2
            self.context.load_cert_chain(cert, key)

    def get_request(self):
        stream, address = super().get_request()
        stream.settimeout(2)
        if self.context:
            stream = self.context.wrap_socket(stream, server_side=True)
        return stream, address

    def server_bind(self):
        # The listener never needs DNS or the system hostname.
        TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]

    def reap(self):
        for code, room in list(self.rooms.items()):
            if room.expired():
                room.close()
                del self.rooms[code]
                logging.info('Retired forest pid=%d active=%d', room.process.pid, len(self.rooms))

    def lookup(self, request):
        now = time.monotonic()
        while self.recent and self.recent[0] < now-10:
            self.recent.popleft()
        if len(self.recent) >= 24:
            raise Refused('BUSY')
        self.recent.append(now)
        self.reap()
        code = request.get('code')
        create = request.get('action') == 'create'
        if create:
            if len(self.rooms) >= self.capacity:
                raise Refused('BUSY')
            code = secrets.token_hex(4).upper()
            while code in self.rooms:
                code = secrets.token_hex(4).upper()
            self.rooms[code] = Forest(self)
            logging.info('Started forest pid=%d active=%d', self.rooms[code].process.pid, len(self.rooms))
        elif request.get('action') != 'join' or not isinstance(code, str) or not re.fullmatch('[0-9A-F]{8}', code):
            raise Refused('INVALID')
        if code not in self.rooms:
            raise Refused('EXPIRED')
        try:
            return dict(code=code, **self.rooms[code].grant(request))
        except Refused:
            if create:
                self.rooms.pop(code).close()
            raise

    def run(self):
        handler = RotatingFileHandler(self.root/'directory.log',maxBytes=256*1024,backupCount=3)
        logging.basicConfig(level=logging.INFO,format='%(asctime)s %(message)s',handlers=[handler])
        print('BB_DIRECTORY ready', self.server_port, flush=True)
        try:
            while not self.stopping and not (self.root/'stop').exists():
                self.handle_request()
                self.reap()
        finally:
            self.server_close()
            for room in self.rooms.values():
                room.close()
            print('BB_DIRECTORY stopped', flush=True)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def setup(self):
        super().setup()
        self.connection.settimeout(2)

    def do_POST(self):
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if self.path != '/rooms' or not 0 < length <= 512 or self.headers.get_content_type() != 'application/json':
                raise Refused('INVALID')
            request = json.loads(self.rfile.read(length))
            if not isinstance(request, dict):
                raise Refused('INVALID')
            response = self.server.lookup(request)
        except Refused as error:
            response = dict(error=str(error))
        except (ValueError, OSError, RecursionError):
            response = dict(error='INVALID')
        data = json.dumps(response).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(data)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--app', required=True, type=Path)
    source = parser.add_mutually_exclusive_group()
    source.add_argument('--project', type=Path)
    source.add_argument('--pack', type=Path)
    parser.add_argument('--runtime', required=True, type=Path)
    parser.add_argument('--port', type=int, default=27432)
    parser.add_argument('--room-ports', nargs=2, type=int, metavar=('FIRST','LAST'),
                        help='Inclusive loopback WSS port range for a trusted TCP gateway')
    parser.add_argument('--cert', type=Path)
    parser.add_argument('--key', type=Path)
    parser.add_argument('--ttl', type=int, default=600)
    options = parser.parse_args()
    if not 5 <= options.ttl <= 3600 or not 1024 <= options.port <= 65535:
        parser.error('Expected a 5–3600 second lifetime and unprivileged port')
    if bool(options.cert) != bool(options.key):
        parser.error('Pass both --cert and --key for HTTPS and WSS')
    ports = (0,)
    if options.room_ports:
        first, last = options.room_ports
        if not options.cert or not 1024 <= first <= last <= 65535 or last-first >= 64 or first <= options.port <= last:
            parser.error('Use 1–64 unprivileged room ports separate from the directory, with TLS')
        ports = range(first, last+1)
    command = [options.app.resolve(strict=True), '--headless']
    if options.project:
        command += ['--path', options.project.resolve(strict=True), 'res://server/forest_server.tscn']
    elif options.pack:
        command += ['--main-pack',options.pack.resolve(strict=True)]
    root = options.runtime.resolve()
    root.mkdir(mode=0o700, parents=True, exist_ok=False)
    directory = Directory(options.port, root, command, options.ttl, ports=ports,
                          cert=str(options.cert.resolve(strict=True)) if options.cert else '',
                          key=str(options.key.resolve(strict=True)) if options.key else '')
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: setattr(directory, 'stopping', True))
    directory.run()
