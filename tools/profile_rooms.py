"""Local-only, two-room maximum. Use test_lan.py --profile --route forest."""
import json
import os
import socket
import statistics
import subprocess
import time


def sample(servers, stage, hz):
    baseline = [server.health(snapshot_hz=hz) for server in servers]
    rows = [[] for server in servers]
    for _ in range(12):
        time.sleep(.5)
        for server, series in zip(servers, rows):
            result = subprocess.check_output(['ps','-p',str(server.p.pid),'-o','%cpu=,rss='],
                                             env=dict(os.environ, LC_ALL='C'),text=True)
            cpu, rss = map(float, result.split())
            series.append([cpu,rss/1024,server.health()['physics_ms']])
    for i, (server, series, pre) in enumerate(zip(servers,rows,baseline)):
        post = server.health()
        seconds = post['updated']-pre['updated']
        up, down = [(post[k]-pre[k])/seconds for k in ('enet_rx','enet_tx')]
        cpu, rss, physics = [round(statistics.mean(col),3) for col in zip(*series)]
        if stage != 'empty':
            assert post['attempt'] == 1 and post['tick'] - pre['tick'] > 280 and min(up,down)>0, post
        print('PROFILE',json.dumps(dict(hz=hz,stage=stage,instance=i,seconds=round(seconds,2),
              cpu=cpu,rss_mib=rss,physics_ms=physics,rx=round(up),tx=round(down),
              total_mb_hour=round((up+down)*.0036,2))))


def profile(root, server_type, client_type):
    for hz in (30,20):
        os.environ['BB_SNAPSHOT_HZ'] = str(hz)
        servers, clients = [], []
        try:
            for index in range(2):
                with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                    sock.bind(('127.0.0.1',0))
                    port = sock.getsockname()[1]
                name = f'{hz}-{index}'
                server = server_type(root/name,port)
                servers.append(server)
                server.health(players=0,bikes=0)
                if index == 0:
                    sample(servers,'empty',hz)
                for slot in range(2):
                    client = client_type(root,f'{name}-{slot}',port)
                    clients.append(client)
                    start = time.monotonic()
                    client.send('join 127.0.0.1')
                    client.wait(state=2,slot=slot)
                    print('JOIN_MS',hz,index,slot,round((time.monotonic()-start)*1000))
                    client.send(f'seat {slot+1}')
                for client in clients[-2:]:
                    client.wait(role=[1,2])
                    client.send('ready')
                for client in clients[-2:]:
                    client.wait(state=4,attempt=1)
                    client.send('drive')
                time.sleep(1)
                sample(servers,'single' if index == 0 else 'pair',hz)
                for client in clients:
                    state = client.wait(state=4,attempt=1,falls=0,authority=False)
                    assert min(state['valid']) > 0 and abs(state['valid'][0]-state['valid'][1]) <= 1
                    assert sum(state['valid']) <= state['count']
        finally:
            clean = [obj.close() for obj in clients+servers]
            assert all(clean)
