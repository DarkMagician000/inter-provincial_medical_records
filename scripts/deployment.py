"""Resolve the lab endpoints from the three machine addresses."""
import ipaddress
from pathlib import Path
import subprocess
import sys
import time
import tomllib


def read_config(path=Path(__file__).resolve().parents[1] / 'deploy.toml'):
    with path.open('rb') as source:
        config = tomllib.load(source)
    sites = config['sites']
    expected = {'tayninh': 1, 'hcm': 2, 'cantho': 3, 'dongnai': 4}
    if (config['dbname'] != 'hospital' or set(sites) != set(expected)
            or sites['tayninh'].get('central') is not True):
        raise ValueError('Expected hospital, four sites and tayninh as central')
    seen = set()
    for name, site in {**sites, 'ref': config['ref']}.items():
        site['ip'] = str(ipaddress.ip_address(config['machines'][site['machine']]['ip']))
        port = site['port']
        if type(port) is not int or not 1 <= port <= 65535 or (site['ip'], port) in seen:
            raise ValueError(f'Invalid or duplicate endpoint for {name}')
        seen.add((site['ip'], port))
        if name in expected and (type(site['site_no']) is not int or site['site_no'] != expected[name]):
            raise ValueError(f'Invalid site_no for {name}')
    return config


def wait(endpoints):
    deadline = time.monotonic() + 120
    while time.monotonic() < deadline:
        missing = []
        for name, site in endpoints.items():
            try:
                result = subprocess.run(['docker', 'exec', 'final_tayninh', 'pg_isready', '-h', site['ip'],
                                         '-p', str(site['port']), '-t', '1'], stdout=subprocess.DEVNULL,
                                        timeout=max(0, deadline - time.monotonic()))
                if result.returncode == 0:
                    continue
            except subprocess.TimeoutExpired:
                pass
            machine = site['machine']
            missing.append(f"{name} ({site['ip']}:{site['port']}): chạy make up MACHINE={machine} trên máy {machine}, mở tường lửa")
        if not missing:
            return
        print('\n'.join(missing), flush=True)
        time.sleep(max(0, min(2, deadline - time.monotonic())))
    sys.exit('Trạm chưa sẵn sàng sau 120 s')


if __name__ == '__main__':
    config = read_config()
    endpoints = {**config['sites'], 'ref': config['ref']}
    if sys.argv[1:] == ['wait']:
        wait(endpoints)
    else:
        for name, site in endpoints.items():
            print(name, site['ip'], site['port'], site.get('site_no', 0), sep='\t')
