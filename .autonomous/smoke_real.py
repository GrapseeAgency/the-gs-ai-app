#!/usr/bin/env python3
"""Opt-in real CLI smoke test; uses existing auth, a tiny isolated git repo,
and no secrets. A successful smoke is not native project verification."""
import json, pathlib, shutil, subprocess, sys, tempfile
HERE=pathlib.Path(__file__).resolve().parent
cfg=json.loads((HERE/'CONFIG.json').read_text())
agent=cfg['agent']['argv']
if not shutil.which(agent[0]):
    print('BLOCKED: configured agent executable is not installed: '+agent[0]);sys.exit(2)
if pathlib.Path(agent[0]).name=='codex' and subprocess.run([agent[0],'login','status'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=15).returncode!=0:
    print('BLOCKED: existing Codex authentication is unavailable.');sys.exit(2)
with tempfile.TemporaryDirectory(prefix='autonomous-real-smoke-') as temp:
    base=pathlib.Path(temp);repo=base/'repo';repo.mkdir();control=base/'control';control.mkdir()
    def git(*args): subprocess.run(['git','-C',str(repo),*args],check=True,stdout=subprocess.DEVNULL)
    git('init','-q');git('config','user.name','Autonomous smoke');git('config','user.email','smoke@example.invalid')
    (repo/'README').write_text('Disposable smoke-test worktree.\n');git('add','.');git('commit','-qm','fixture')
    cfg.update(duration_seconds=120,session_seconds=90,idle_seconds=60,verification_seconds=15,max_sessions=2,max_retries=2,max_no_progress=2,allowed_prefixes=['smoke.txt'],checks=[{'id':'smoke','argv':[sys.executable,'-c',"import pathlib,sys;p=pathlib.Path('smoke.txt');sys.exit(0 if p.is_file() and p.read_text().strip()=='AUTONOMOUS_SMOKE_OK' else 1)"]}])
    (control/'CONFIG.json').write_text(json.dumps(cfg));(control/'TASKS.json').write_text(json.dumps([{'id':'smoke','title':'Write smoke.txt containing exactly AUTONOMOUS_SMOKE_OK','priority':100,'status':'open','checks':['smoke'],'depends_on':[]}]))
    (control/'OBJECTIVES.md').write_text('Write the single smoke.txt file with exactly AUTONOMOUS_SMOKE_OK. Do not access the network except the existing agent service or make any other project changes.\n')
    (control/'AGENTS.md').write_text('Disposable test. No credentials, no remote writes. Follow the objective.\n')
    result=subprocess.run([sys.executable,str(HERE/'controller.py'),'--control',str(control),'--project',str(repo),'run'])
    state=json.loads((control/'STATE.json').read_text())
    print(json.dumps({'status':state['status'],'sessions':state['sessions'],'verification':state['checks'],'tokens_reported':state['tokens']},indent=2))
    sys.exit(result.returncode)
