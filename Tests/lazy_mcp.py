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
candidates = [root / 'dist/Jarvisa Control.app', Path('/Applications/Jarvisa Control.app'),
              Path.home() / 'Applications/Jarvisa Control.app']
default_app = next((p for p in candidates if (p / 'Contents/MacOS/JarvisaControl').is_file()), candidates[0])
parser.add_argument('--app', type=Path, default=default_app)
app = parser.parse_args().app.resolve()
plugin = root / 'plugin-marketplace/plugins/jarvisa-control'
version = json.loads((plugin / '.codex-plugin/plugin.json').read_text())['version']
config = json.loads((plugin / '.mcp.json').read_text())['mcpServers']['jarvisa-control']
launcher = [config['command'], *config['args']]
expected_tools = {
    'get_status', 'list_displays', 'list_apps', 'capture_screen', 'capture_displays',
    'inspect_buttons', 'press_button', 'enable_control', 'stop_control', 'mouse',
    'type_text', 'press_key',
}
assert version == '2.0.0-beta.3'
assert f'/jarvisa-control/{version}/lazy-mcp.rb' in config['args'][-1]
marketplace = json.loads((root / 'plugin-marketplace/.agents/plugins/marketplace.json').read_text())
assert marketplace['name'] == 'jarvisa-local'
assert any(p['name'] == 'jarvisa-control' and p['source']['path'] == './plugins/jarvisa-control'
           for p in marketplace['plugins'])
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
            assert init['serverInfo']['version'] == version
            assert len(tools) == len(expected_tools)
            assert {t['name'] for t in tools} == expected_tools
            declared = {t['name']: t for t in tools}
            for name in ('capture_displays', 'inspect_buttons'):
                assert declared[name]['annotations']['readOnlyHint'] is True
            press = declared['press_button']
            assert press['annotations']['readOnlyHint'] is False
            assert set(press['inputSchema']['required']) == {'target_app', 'button_id', 'label'}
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
    print('PASS: offline discovery, 12 matching tools, native and relayed status, EOF')
