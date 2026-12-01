#!/usr/bin/env python3
"""Real subprocess integration tests. Fixture is NOT an AI agent."""
import json, os, pathlib, subprocess, sys, tempfile, time, unittest
HERE=pathlib.Path(__file__).resolve().parent
CONTROLLER=HERE/'controller.py'
FIXTURE=r'''
import json, pathlib, sys, time
p=pathlib.Path('.')
ctx=sys.stdin.read()
assert 'Next task:' in ctx and 'Remaining seconds:' in ctx
count=p/'count.txt'
n=int(count.read_text())+1 if count.exists() else 1
mode=sys.argv[1]
if mode!='nothing': count.write_text(str(n))
if mode=='slow': time.sleep(60)
if mode=='interrupted' and n==1:
    print(json.dumps({'type':'turn.failed','error':{'message':'fixture context exhausted'}}),flush=True)
    sys.exit(9)
if mode=='scope': (p/'outside.txt').write_text('out-of-scope')
if mode in ('progress','interrupted') and n==2 or mode=='immediate':
    (p/'result.txt').write_text('verified')
report={'done':True,'findings':['Fixture session '+str(n)],'discoveries':[{'id':'discovered','title':'Check result','priority':75,'checks':['result'],'depends_on':[]}]}
(p/'.autonomous'/'inbox.json').write_text(json.dumps(report))
print(json.dumps({'type':'turn.completed','usage':{'input_tokens':7,'output_tokens':3}}),flush=True)
'''
class ControllerTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.base=pathlib.Path(self.temp.name)
        self.project=self.base/'repo';self.project.mkdir()
        self.control=self.base/'.autonomous';self.control.mkdir()
        subprocess.run(['git','init','-q',str(self.project)],check=True)
        self.git('config','user.email','fixture@example.invalid');self.git('config','user.name','Fixture')
        (self.project/'README').write_text('fixture');self.git('add','.');self.git('commit','-qm','baseline')
        self.fixture=self.base/'fixture.py';self.fixture.write_text(FIXTURE)
        self.cfg={'duration_seconds':60,'session_seconds':10,'idle_seconds':8,'verification_seconds':5,'max_sessions':5,'max_retries':3,'max_no_progress':2,'concurrent_sessions':1,'max_rss_mb':512,'max_cpu_seconds':0,'token_budget':None,'cost_budget_usd':None,'input_usd_per_million':None,'output_usd_per_million':None,'allowed_prefixes':['count.txt','result.txt'],'agent':{'argv':[sys.executable,str(self.fixture),'progress']},'checks':[{'id':'result','argv':[sys.executable,'-c',"import pathlib,sys; p=pathlib.Path('result.txt');sys.exit(0 if p.exists() and p.read_text()=='verified' else 1)"]}]}
        self.tasks=[{'id':'original','title':'Create verified result','priority':90,'checks':['result'],'status':'open','attempts':0,'depends_on':[]}]
        self.write()
    def tearDown(self): self.temp.cleanup()
    def git(self,*args):subprocess.run(['git','-C',str(self.project),*args],check=True,stdout=subprocess.DEVNULL)
    def write(self):
        (self.control/'CONFIG.json').write_text(json.dumps(self.cfg));(self.control/'TASKS.json').write_text(json.dumps(self.tasks))
        for name in ['OBJECTIVES','AGENTS','MEMORY','DECISIONS','RESEARCH','ERRORS','VERIFICATION','CHECKPOINT']:
            (self.control/(name+'.md')).write_text('# '+name+'\n')
    def args(self,cmd='run'):
        return [sys.executable,str(CONTROLLER),'--control',str(self.control),'--project',str(self.project),cmd]
    def runit(self,cmd='run'):
        return subprocess.run(self.args(cmd),capture_output=True,text=True,timeout=40)
    def state(self):return json.loads((self.control/'STATE.json').read_text())
    def wait_active(self,kind='agent'):
        end=time.monotonic()+12
        while time.monotonic()<end:
            try:
                a=self.state()['active']
                if a and a['kind']==kind:return
            except (OSError,KeyError):pass
            time.sleep(.05)
        self.fail('Never entered active session')
    def test_continuation_reject_done_and_discover(self):
        x=self.runit();self.assertEqual(x.returncode,0,x.stderr+x.stdout)
        s=self.state();self.assertEqual(s['sessions'],2);self.assertEqual(s['status'],'verified');self.assertEqual(s['tokens'],20)
        self.assertIn('discovered',[t['id'] for t in s['tasks']]);self.assertTrue(all(t['status']=='verified' for t in s['tasks']))
        self.assertEqual(self.runit('resume').returncode,0);self.assertEqual(self.state()['sessions'],2)
    def test_failure_recovers(self):
        self.cfg['agent']['argv'][-1]='interrupted';self.write()
        x=self.runit();self.assertEqual(x.returncode,0,x.stderr+x.stdout);self.assertEqual(self.state()['sessions'],2)
        self.assertIn('exit=9',(self.control/'ERRORS.md').read_text())
    def test_time_budget(self):
        self.cfg.update(duration_seconds=3,session_seconds=20);self.cfg['agent']['argv'][-1]='slow';self.write()
        start=time.monotonic();x=self.runit();self.assertEqual(x.returncode,2,x.stderr);self.assertEqual(self.state()['status'],'budget_exhausted');self.assertLess(time.monotonic()-start,10)
        self.assertEqual(self.runit('resume').returncode,2);self.assertEqual(self.state()['sessions'],1)
    def test_manual_stop_and_resume(self):
        self.cfg['agent']['argv'][-1]='slow';self.write()
        p=subprocess.Popen(self.args(),stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            self.wait_active();time.sleep(.5)
            self.assertEqual(self.runit('stop').returncode,0)
            p.communicate(timeout=10);self.assertEqual(self.state()['status'],'stopped')
            self.fixture.write_text(FIXTURE.replace("if mode=='slow': time.sleep(60)","if mode=='slow': mode='immediate'"))
            x=self.runit('resume');self.assertEqual(x.returncode,0,x.stderr+x.stdout);self.assertEqual(self.state()['sessions'],2)
        finally:
            if p.poll() is None:p.kill();p.communicate()
    def test_controller_killed_recovery_and_lock(self):
        self.cfg['agent']['argv'][-1]='slow';self.write()
        p=subprocess.Popen(self.args(),stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            self.wait_active();time.sleep(.4)
            duplicate=self.runit();self.assertEqual(duplicate.returncode,3);self.assertIn('lease',duplicate.stderr)
            p.kill();p.communicate(timeout=10)
            self.fixture.write_text(FIXTURE.replace("if mode=='slow': time.sleep(60)","if mode=='slow': mode='immediate'"))
            deadline=time.monotonic()+8
            while True:
                x=self.runit('resume')
                if x.returncode!=3 or time.monotonic()>deadline:break
                time.sleep(.2)
            self.assertEqual(x.returncode,0,x.stderr+x.stdout);self.assertEqual(self.state()['sessions'],2)
        finally:
            if p.poll() is None:p.kill();p.communicate()
    def test_scope_violation_preserves_work(self):
        self.cfg['agent']['argv'][-1]='scope';self.write()
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr);self.assertEqual(self.state()['status'],'blocked');self.assertTrue((self.project/'outside.txt').exists())
    def test_token_budget(self):
        self.cfg['token_budget']=10;self.write();x=self.runit()
        self.assertEqual(x.returncode,2,x.stderr);self.assertEqual(self.state()['status'],'budget_exhausted');self.assertEqual(self.state()['sessions'],1)
    def test_corrupt_state_fails_closed(self):
        (self.control/'STATE.json').write_text('{corrupt');x=self.runit();self.assertEqual(x.returncode,3);self.assertIn('JSONDecodeError',x.stderr);self.assertFalse((self.project/'count.txt').exists())
    def test_missing_agent_fails_closed(self):
        self.cfg['agent']['argv']=['absent-agent-fixture'];self.write();x=self.runit();self.assertEqual(x.returncode,2,x.stderr);self.assertEqual(self.state()['status'],'blocked');self.assertEqual(self.state()['sessions'],0)
    def test_false_done_without_progress_bounded(self):
        self.cfg['agent']['argv'][-1]='nothing';self.write();x=self.runit();self.assertEqual(x.returncode,2,x.stderr);self.assertEqual(self.state()['status'],'blocked');self.assertLessEqual(self.state()['sessions'],5)
    def test_dirty_worktree_not_touched(self):
        (self.project/'user.txt').write_text('existing work');x=self.runit();self.assertEqual(x.returncode,3);self.assertFalse((self.project/'count.txt').exists());self.assertEqual((self.project/'user.txt').read_text(),'existing work')
    def test_review_gate_requires_current_external_approval(self):
        self.cfg['agent']['argv'][-1]='immediate';self.cfg['checks'].append({'id':'visual','kind':'review'});self.tasks[0]['checks'].append('visual');self.write()
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertEqual(self.state()['status'],'blocked');self.assertEqual(self.state()['sessions'],1)
        approved=subprocess.run(self.args('approve-review')+['--gate','visual','--evidence','fixture reviewed','--approve'],capture_output=True,text=True)
        self.assertEqual(approved.returncode,0,approved.stderr)
        x=self.runit('resume');self.assertEqual(x.returncode,0,x.stderr+x.stdout)
        (self.project/'count.txt').write_text('4')
        x=self.runit('resume');self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertEqual(self.state()['status'],'blocked')
        self.assertFalse(self.state()['checks']['visual']['passed'])
    def test_missing_verifier_is_not_a_pass_or_retry_loop(self):
        self.cfg['checks'][0]['requires_executables']=['absent-verifier-fixture'];self.write()
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertEqual(self.state()['sessions'],0);self.assertFalse(self.state()['checks']['result']['passed'])
    def test_cyclic_tasks_rejected(self):
        self.tasks[0]['depends_on']=['second'];self.tasks.append({'id':'second','title':'cycle','priority':1,'checks':['result'],'status':'open','depends_on':['original']});self.write()
        x=self.runit();self.assertEqual(x.returncode,3);self.assertIn('Cyclic',x.stderr)
    def test_idle_watchdog(self):
        self.cfg.update(idle_seconds=1,max_retries=1,max_sessions=2);self.cfg['agent']['argv'][-1]='slow';self.write()
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertIn('idle_timeout',(self.control/'ERRORS.md').read_text())
    def test_estimated_cost_budget(self):
        self.cfg.update(cost_budget_usd=10,input_usd_per_million=1000000,output_usd_per_million=1000000);self.write()
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertEqual(self.state()['status'],'budget_exhausted');self.assertEqual(self.state()['estimated_cost_usd'],10)
    def test_unreported_usage_fails_closed(self):
        self.cfg['token_budget']=100;self.write();self.fixture.write_text(FIXTURE.replace("'type':'turn.completed'","'type':'unknown.event'"))
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertTrue(self.state()['usage_unknown']);self.assertEqual(self.state()['sessions'],1)
    def test_memory_watchdog(self):
        self.cfg.update(max_rss_mb=64,max_retries=1,max_sessions=2);self.cfg['agent']['argv'][-1]='slow';self.write()
        self.fixture.write_text(FIXTURE.replace("if mode=='slow': time.sleep(60)","if mode=='slow':\n    payload=bytearray(128*1024*1024);time.sleep(10)"))
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout);self.assertIn('memory_limit',(self.control/'ERRORS.md').read_text())
    def test_unsupported_blocker_cannot_prevent_required_repair(self):
        self.fixture.write_text(FIXTURE.replace("report={'done':True,", "report={'blocked':[{'id':'repair-result','reason':'claimed impossible','evidence':'unsupported'}],'done':True,"))
        x=self.runit();self.assertEqual(x.returncode,0,x.stderr+x.stdout)
        self.assertEqual(self.state()['sessions'],2)
        self.assertIn('Agent-reported blocker (unverified)',(self.control/'ERRORS.md').read_text())

    def test_project_auth_error_does_not_block_agent(self):
        self.fixture.write_text(FIXTURE.replace("report={'done':True,", "print(json.dumps({'type':'item.completed','item':{'type':'command_execution','exit_code':1,'aggregated_output':'HTTP 401 Unauthorized'}}),flush=True)\nreport={'done':True,"))
        x=self.runit();self.assertEqual(x.returncode,0,x.stderr+x.stdout)
        self.assertEqual(self.state()['sessions'],2)

    def test_diagnostic_retains_location_not_secret(self):
        from controller import diagnostic
        source=self.project/'example.kt';source.write_text('fixture')
        record=diagnostic(b'example.kt:12:4: error: unresolved reference secret=fixture-private-value',self.project,'stderr')
        self.assertEqual(record['category'],'unresolved_symbol')
        self.assertEqual(record['source'],'example.kt');self.assertEqual(record['line'],12)
        self.assertEqual(record['column'],4);self.assertNotIn('fixture-private-value',json.dumps(record))

    def test_auth_preflight_does_not_launch_agent(self):
        self.cfg['agent']['auth_check_argv']=[sys.executable,'-c','raise SystemExit(1)'];self.write()
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout)
        self.assertEqual(self.state()['sessions'],0)
        self.assertIn('authorization check failed',(self.control/'ERRORS.md').read_text())

    def test_agent_authentication_failure_not_retried(self):
        self.fixture.write_text("import json;print(json.dumps({'type':'turn.failed','error':{'message':'Authentication failed: invalid API key sk-secret-example-DO-NOT-LOG'}}))")
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout)
        self.assertEqual(self.state()['sessions'],1)
        self.assertEqual(self.state()['last_result']['reason'],'agent_turn_failed')
        logs=(self.control/'ERRORS.md').read_text()
        self.assertIn('authentication_failed',logs);self.assertNotIn('sk-secret-example',logs)

    def test_gate_source_mutation_stops_next_gate(self):
        self.cfg['checks']=[{'id':'result','argv':[sys.executable,'-c',"from pathlib import Path;Path('outside.txt').write_text('mutation')"]},
            {'id':'later','argv':[sys.executable,'-c',"from pathlib import Path;Path('result.txt').write_text('must not run')"]}]
        self.write();x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout)
        self.assertEqual(self.state()['sessions'],0)
        self.assertFalse((self.project/'result.txt').exists())
        self.assertFalse(self.state()['checks']['result']['passed'])

    def test_scope_rejects_new_symlink(self):
        self.fixture.write_text("import pathlib; pathlib.Path('result.txt').symlink_to('/etc/hosts')")
        x=self.runit();self.assertEqual(x.returncode,2,x.stderr+x.stdout)
        self.assertEqual(self.state()['status'],'blocked');self.assertTrue((self.project/'result.txt').is_symlink())
        self.assertEqual(self.state()['sessions'],1)

    def test_silent_productive_cpu_not_stalled(self):
        self.cfg.update(idle_seconds=1,session_seconds=8);self.cfg['agent']['argv'][-1]='immediate';self.write()
        self.fixture.write_text(FIXTURE.replace("if mode=='slow': time.sleep(60)","if mode=='immediate':\n    until=time.process_time()+2.0\n    while time.process_time()<until: pass"))
        x=self.runit();self.assertEqual(x.returncode,0,x.stderr+x.stdout)
        self.assertEqual(self.state()['sessions'],1)

    @unittest.skipUnless(sys.platform.startswith('linux'),'Linux process table fixture')
    def test_killed_worker_cleans_up_agent_before_restarting(self):
        self.cfg['agent']['argv'][-1]='immediate';self.write()
        worker_pid=self.base/'worker.pid'
        self.fixture.write_text(FIXTURE.replace("if mode=='slow': time.sleep(60)",f"if n==1:\n    import os\n    pathlib.Path({str(worker_pid)!r}).write_text(str(os.getppid()))\n    time.sleep(5)\n    (p/'orphan.txt').write_text('leaked')"))
        process=subprocess.Popen(self.args(),stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            self.wait_active();deadline=time.monotonic()+5;worker=None
            while time.monotonic()<deadline:
                if worker_pid.exists():
                    value=worker_pid.read_text().strip()
                    if value.isdigit(): worker=int(value);break
                time.sleep(.05)
            self.assertIsNotNone(worker)
            os.kill(worker,9)
            out,err=process.communicate(timeout=15)
            self.assertEqual(process.returncode,0,(out,err));self.assertEqual(self.state()['sessions'],2)
            time.sleep(5.1)
            self.assertFalse((self.project/'orphan.txt').exists())
        finally:
            if process.poll() is None:process.kill();process.communicate()

if __name__=='__main__':unittest.main(verbosity=2)
