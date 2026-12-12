"""Read-only checks for the packaged app and plugin, using an isolated cache."""
import argparse
import json
import os
from pathlib import Path
import select
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--app', type=Path, default=root / 'App/Jarvisa Control.app')
app = parser.parse_args().app.resolve()
plugin = root / 'plugin-marketplace/plugins/jarvisa-control'
version = json.loads((plugin / '.codex-plugin/plugin.json').read_text())['version']
config = json.loads((plugin / '.mcp.json').read_text())['mcpServers']['jarvisa-control']
launcher = [config['command'], *config['args']]
native = app / 'Contents/MacOS/JarvisaControl'
if not native.is_file():
    parser.error('Provide --app pointing to a Jarvisa Control.app bundle')


def check(argv, env, missing=False):
    with subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          env=env, bufsize=0) as proc:
        def request(n, method, params):
            msg = dict(jsonrpc='2.0', method=method, params=params)
            if n is not None:
                msg['id'] = n
            proc.stdin.write(json.dumps(msg).encode() + b'\n')
            if n is None:
                return
            if not select.select([proc.stdout], [], [], 15)[0]:
                raise TimeoutError(method)
            answer = json.loads(proc.stdout.readline())
            assert answer['id'] == n, method
            return answer

        try:
            init = request(1, 'initialize', dict(protocolVersion='2025-11-25',
                capabilities={}, clientInfo=dict(name='local-test', version='1')))['result']
            request(None, 'notifications/initialized', {})
            tools = request(2, 'tools/list', {})['result']['tools']
            assert len(tools) == 9
            assert request(3, 'ping', {})['result'] == {}
            if not missing:
                for n in (4, 5):
                    state = request(n, 'tools/call', dict(name='get_status', arguments={}))
                    assert state['result']['structuredContent']['controlEnabled'] is False
            return init, tools
        finally:
            proc.stdin.close()
            try:
                assert proc.wait(timeout=8) == 0
            except subprocess.TimeoutExpired:
                proc.terminate()
                raise


with tempfile.TemporaryDirectory(prefix='Jarvisa test ') as folder:
    cache = Path(folder) / 'plugins/cache/jarvisa-local/jarvisa-control' / version
    shutil.copytree(plugin, cache)
    env = dict(os.environ, CODEX_HOME=folder, JARVISA_APP_PATH=str(app))
    offline = check(launcher, dict(env, JARVISA_APP_PATH=str(cache / 'missing.app')), True)
    direct = check([str(native), '--mcp'], env)
    via_plugin = check(launcher, env)
    assert offline == direct == via_plugin, 'Refresh catalog.json from the native server'
    print('PASS: offline discovery, 9 matching tools, native and relayed status, EOF')
