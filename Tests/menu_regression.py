"""Isolated AppKit harness for live NSStatusItems and distributed STOP.
Run from a macOS desktop with python3 -B Tests/menu_regression.py. No MCP server,
screen capture, input subsystem, hotkeys or access requests are included.
"""
import json,os,subprocess,time,tempfile,uuid,shutil,atexit,platform
from pathlib import Path
assert platform.system() == 'Darwin'
src=Path(__file__).resolve().parents[1]/'Sources'
os.umask(0o077)
cache=Path(tempfile.gettempdir())
cache.mkdir(exist_ok=True,parents=True)
root=Path(tempfile.mkdtemp(prefix='JarvisaMenu-',dir=cache))
atexit.register(shutil.rmtree,root)
os.chdir(root)
for name in ['main.swift','AppModel.swift']:
    shutil.copyfile(src/name,root/(name+'.source'))
app=(root/'main.swift.source').read_text()
model=(root/'AppModel.swift.source').read_text()
def chunk(t,a,b):return t[t.index(a):t.index(b,t.index(a)+len(a))]
# Only the relevant methods and state are compiled. UI actions other than
# STOP are inert; no capture or input implementation is linked.
code=r'''import AppKit
import Combine
import Foundation
@MainActor final class AppModel: ObservableObject {
    var stopGeneration=UUID(), actionGeneration=UUID(), stopped=false
    var actionTask:Task<Void,Never>?
    func record(_ string:String) {}
    static let stopMessage=Notification.Name("it.krizar.prova.menu."+CommandLine.arguments[1])
''' + chunk(model,'    @Published var actionBusy','    @Published var x =') + chunk(model,'    func stopAllSessions()', '    func record(')+'''
}
@MainActor final class AppDelegate:NSObject {
    let model=AppModel()
    @objc func showWindow() {}
    @objc func takeSnapshot() {}
    @objc func quit() {}
''' + chunk(app,'    private var statusItem:', '    var mcpServer:') + chunk(app,'    let isMCP =','    func applicationDidFinishLaunching') + chunk(app,'    @objc func stopControl()', '    @objc func quit()')+r'''
    func setUp(){
''' + chunk(app, '        DistributedNotificationCenter.default().addObserver', '        let mainMenu =') + '''
    }
    func state()->String {
        guard let item=statusItem else {return "none"}
        guard let m=item.menu, let button=item.button, button.image != nil,
              item.isVisible, let s=m.item(withTitle:"STOP controllo"),
              s.action == #selector(stopControl), s.target === self else {return "invalid"}
        if isMCP {
            return m.items.count == 1 && button.toolTip?.contains("Esc")==true ? "stop" : "invalid"
        }
        return m.items.count == 5 && m.item(withTitle:"Snapshot nella chat") != nil && button.toolTip=="Jarvisa Control" ? "main" : "invalid"
    }
    func run() {
        let role=CommandLine.arguments[2]
        let folder=URL(fileURLWithPath:CommandLine.arguments[3])
        let cmds=folder.appendingPathComponent("cmd")
        var last="", seen=""
        let end=Date().addingTimeInterval(15)
        setUp()
        defer {if let s=statusItem {NSStatusBar.system.removeStatusItem(s)}}
        while Date()<end {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            let req=(try? String(contentsOf:cmds,encoding:.utf8)) ?? "idle"
            if req != last {
                last=req
                switch req {
                  case "exit":return
                  case "one" where role=="H1", "two" where role=="H2" || role=="H3":
                     model.controlEnabled=true
                     model.actionBusy=true
                  case "stopMain" where role=="GUI", "stopPeer" where role=="H2":
                     if statusItem != nil {stopControl()}
                  default:break
                }
            }
            let curr="\(req) \(state()) \(model.controlEnabled) \(model.actionBusy) \(model.actionOutcome)"
            if curr != seen {
                try! curr.write(to:folder.appendingPathComponent(role),atomically:true,encoding:.utf8)
                seen=curr
            }
        }
        exit(9)
    }
}
MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    let target=AppDelegate()
    target.run()
}
'''
assert 'it.krizar.jarvisa-control.stop' not in code
assert all(x not in code for x in ('CGEvent','MCPServer','SCStream','RegisterEventHotKey','AXIsProcessTrusted'))
(root/'main.swift').write_text(code)
env=dict(PATH='/usr/bin:/bin',HOME=str(root),CFFIXED_USER_HOME=str(root),TMPDIR=str(root),
         CLANG_MODULE_CACHE_PATH=str(root/'modules'))
if 'DEVELOPER_DIR' in os.environ: env['DEVELOPER_DIR']=os.environ['DEVELOPER_DIR']
sdk=os.environ.get('SDKROOT') or subprocess.check_output(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path'],env=env,text=True).strip()
subprocess.run(['/usr/bin/xcrun','swiftc','-swift-version','5','-sdk',sdk,
                '-target',platform.machine()+'-apple-macos13.0','main.swift','-o','Probe'],env=env,check=True)
run=Path(tempfile.mkdtemp(dir=root));token=str(uuid.uuid4())
roles=['GUI','H1','H2','H3']
procs=[]
out=[]
try:
    for r in roles:
        procs.append(subprocess.Popen([str(root/'Probe'),token,r,str(run)]+([] if r=='GUI' else ['--mcp']),env=env))
    def phase(cmd,active,stopped):
        (run/'next').write_text(cmd)
        (run/'next').replace(run/'cmd')
        expected=[]
        for r in roles:
            on=r in active
            expected.append(' '.join([cmd,'main' if r=='GUI' else ('stop' if on else 'none'),('true true' if on else 'false false'),'cancelled' if r in stopped else 'idle']))
        until=time.monotonic()+3
        while True:
            states=[(run/r).read_text() if (run/r).exists() else '' for r in roles]
            if states==expected:break
            if time.monotonic()>=until:raise RuntimeError([cmd,states,expected,[p.poll() for p in procs]])
            time.sleep(.015)
        out.append(dict(zip(roles,states)))
        print(cmd,[x.split()[1] for x in states],flush=True)
    phase('idle',[],[])
    phase('one',['H1'],[])
    phase('stopMain',[],['H1'])
    phase('two',['H2','H3'],['H1'])
    phase('stopPeer',[],['H1','H2','H3'])
finally:
    (run/'cmd').write_text('exit')
    for p in procs:
        try:p.wait(timeout=2)
        except subprocess.TimeoutExpired:p.terminate();p.wait(timeout=1)
assert all(p.returncode==0 for p in procs)
print(json.dumps(out,ensure_ascii=False))
print('PASS: 4 processes, 5 phases, private STOP, 0 MCP tools or input events')
