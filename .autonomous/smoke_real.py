#!/usr/bin/env python3
"""Two-session, real-agent smoke test on a disposable Git worktree.
Uses existing authorized CLI authentication. Does not edit the user's project.
"""
import argparse
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--control', type=pathlib.Path, default=HERE)
    args = parser.parse_args()
    cfg = json.loads((args.control / 'CONFIG.json').read_text())
    agent = cfg['agent']['argv']
    if not shutil.which(agent[0]):
        print('BLOCKED: configured agent executable is not installed: ' + agent[0]); return 2
    auth = cfg['agent'].get('auth_check_argv')
    if auth is None and pathlib.Path(agent[0]).name == 'codex':
        auth = [agent[0], 'login', 'status']
    if auth:
        try:
            probe = subprocess.run(auth, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30)
        except (OSError, subprocess.TimeoutExpired):
            print('BLOCKED: configured authentication probe unavailable.'); return 2
        if probe.returncode != 0:
            print('BLOCKED: existing agent authentication is unavailable.'); return 2
    with tempfile.TemporaryDirectory(prefix='autonomous-real-smoke-') as temp:
        base = pathlib.Path(temp); repo = base / 'repo'; repo.mkdir(); control = base / 'control'; control.mkdir()
        def git(*a): subprocess.run(['git', '-C', str(repo), *a], check=True, stdout=subprocess.DEVNULL)
        git('init', '-q'); git('config', 'user.name', 'Autonomous smoke'); git('config', 'user.email', 'smoke@example.invalid')
        (repo / 'README').write_text('Disposable smoke-test worktree.\n'); git('add', '.'); git('commit', '-qm', 'fixture')
        # Each check is operator-created and outside the writable worktree.
        # Phase two is not eligible to pass before a second actual process launch.
        gate = control / 'verify_smoke.py'
        gate.write_text('''import json,pathlib,sys
phase=int(sys.argv[1]); state=json.loads(pathlib.Path(sys.argv[2]).read_text())
first=pathlib.Path('smoke-first.txt'); second=pathlib.Path('smoke-second.txt')
ok=first.is_file() and first.read_text().strip()=='AUTONOMOUS_FIRST_OK'
if phase==2:
    ok=ok and state['sessions']>=2 and second.is_file() and second.read_text().strip()=='AUTONOMOUS_FIRST_OK:RECOVERED'
sys.exit(0 if ok else 1)
''')
        cfg.update(duration_seconds=240, session_seconds=95, idle_seconds=90, verification_seconds=15,
                   max_sessions=2, max_retries=2, max_no_progress=2,
                   allowed_prefixes=['smoke-first.txt', 'smoke-second.txt'],
                   checks=[{'id':f'phase{i}', 'argv':[sys.executable,str(gate),str(i),str(control/'STATE.json')]} for i in (1,2)])
        (control/'CONFIG.json').write_text(json.dumps(cfg))
        (control/'TASKS.json').write_text(json.dumps([
            {'id':'first','title':'Write smoke-first.txt containing AUTONOMOUS_FIRST_OK','priority':90,'status':'open','checks':['phase1'],'depends_on':[]},
            {'id':'second','title':'Read first file and write smoke-second.txt containing its value followed by :RECOVERED','priority':80,'status':'open','checks':['phase2'],'depends_on':['first']}
        ]))
        (control/'OBJECTIVES.md').write_text('''Two-session live smoke test in a disposable Git worktree. In the first session (next task phase1/first), write only smoke-first.txt containing exactly AUTONOMOUS_FIRST_OK. End that session once its file is written. Do not write the second file yet. In the second session (next task phase2/second), recover the first file from the worktree and write smoke-second.txt containing exactly its contents followed by :RECOVERED. Do not access external services other than the agent service. No other changes. The external controller, not your declaration, determines success.\n''')
        (control/'AGENTS.md').write_text('Disposable smoke test. No credentials or remote writes. Follow the active phase only.\n')
        result = subprocess.run([sys.executable,str(HERE/'controller.py'),'--control',str(control),'--project',str(repo),'run'])
        state_path = control/'STATE.json'
        if not state_path.exists():
            print('BLOCKED: controller could not initialize smoke state.'); return 2
        state = json.loads(state_path.read_text())
        # State sessions are incremented before each worker launch; use actual
        # per-agent result records too, which are produced by the supervisors.
        results=[json.loads(p.read_text()) for p in (control/'logs').glob('*-agent-*.result.json')]
        actual=sum(x.get('reason')=='exit' and x.get('exit_code')==0 for x in results)
        verified=(result.returncode==0 and state.get('status')=='verified' and state.get('sessions')==2 and actual==2)
        print(json.dumps({'status':state.get('status'), 'sessions':state.get('sessions'),
                          'successful_agent_processes':actual, 'verification':state.get('checks'),
                          'tokens_reported':state.get('tokens'), 'two_session_smoke_verified':verified},indent=2))
        return 0 if verified else 2


if __name__=='__main__': sys.exit(main())
