#!/usr/bin/env python3
"""Host tests using actual Git and subprocesses, not a live AI service."""
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
import host


class HostTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.control = self.root/'control'; self.control.mkdir()
        self.project = self.root/'repo'; self.project.mkdir()
        for name in ('host.py', 'controller.py', 'smoke_real.py', 'CONFIG.json'):
            shutil.copyfile(host.ROOT/name, self.control/name)
        for args in [('init','-q'),('config','user.name','Fixture'),('config','user.email','fixture@example.invalid')]:
            subprocess.run(['git','-C',str(self.project),*args], check=True)
        (self.project/'README').write_text('fixture')
        subprocess.run(['git','-C',str(self.project),'add','README'],check=True)
        subprocess.run(['git','-C',str(self.project),'commit','-qm','fixture'],check=True)
        self.agent = {'executable':'/fixture/codex','version_sha256':'fixture','auth_mode':'chatgpt'}
        self.config = host.load(self.control/'CONFIG.json')
        self.mock = patch.object(host, 'auth', return_value=self.agent); self.mock.start()

    def tearDown(self):
        self.mock.stop(); self.tmp.cleanup()

    def receipt(self):
        details = host.preflight(self.control, self.project)
        host.atomic(self.control/'live-smoke.json', {'passed':True,'identity':details['identity']})
        return details

    def test_missing_smoke_and_stale_policy(self):
        details = host.preflight(self.control,self.project)
        with self.assertRaises(host.Blocked): host.check_receipt(self.control,details)
        self.receipt()
        host.check_receipt(self.control,details)
        self.config['max_retries'] += 1; host.atomic(self.control/'CONFIG.json',self.config)
        with self.assertRaises(host.Blocked): host.check_receipt(self.control,host.preflight(self.control,self.project))

    def test_dirty_checkout_is_preserved(self):
        (self.project/'README').write_text('user edits')
        with self.assertRaisesRegex(host.Blocked,'clean dedicated'): host.preflight(self.control,self.project)
        self.assertEqual((self.project/'README').read_text(),'user edits')

    def test_budget_not_reset_on_resume(self):
        host.atomic(self.control/'STATE.json',{'status':'running','project':str(self.project),
            'config_hash':host.digest(self.config),'deadline':time.time()-1})
        with self.assertRaisesRegex(host.Blocked,'expired'): host.preflight(self.control,self.project,True)
        with self.assertRaisesRegex(host.Blocked,'already initialized'): host.preflight(self.control,self.project)

    def test_duplicate_host_lease(self):
        fd=host.lease(self.control)
        try:
            with self.assertRaises(host.Blocked):host.lease(self.control)
        finally:os.close(fd)
        os.close(host.lease(self.control))

    def test_inherited_lease_blocks_other_process(self):
        fd=host.lease(self.control)
        try:
            code='import fcntl,os,sys; fcntl.flock(int(sys.argv[1]),fcntl.LOCK_EX|fcntl.LOCK_NB); print("inherited")'
            result=subprocess.run([sys.executable,'-c',code,str(fd)],pass_fds=(fd,),capture_output=True)
            self.assertEqual(result.returncode,0); self.assertIn(b'inherited',result.stdout)
            with self.assertRaises(host.Blocked):host.lease(self.control)
        finally:os.close(fd)

    def test_crash_restarts_actual_process_and_keeps_deadline(self):
        # This is a supervisor fixture, explicitly not an AI agent.
        (self.control/'controller.py').write_text('''import json,os,pathlib,signal,time
p=pathlib.Path(__file__).parent/'STATE.json'
if not p.exists():
 p.write_text(json.dumps({'status':'running','sessions':1,'deadline':time.time()+30}))
 os.kill(os.getpid(),signal.SIGKILL)
s=json.loads(p.read_text());s.update(status='verified',sessions=2);p.write_text(json.dumps(s))
''')
        self.receipt()
        self.assertEqual(host.supervise(self.control,self.project,False),0)
        state=host.load(self.control/'STATE.json'); self.assertEqual(state['sessions'],2)
        self.assertEqual(host.load(self.control/'host-result.json')['restart_attempt'],1)
        self.assertLessEqual(state['deadline']-time.time(),30)

    def test_no_restart_on_controlled_block(self):
        (self.control/'controller.py').write_text('''import json,pathlib,time,sys
p=pathlib.Path(__file__).parent/'STATE.json';p.write_text(json.dumps({'status':'blocked','sessions':1,'deadline':time.time()+30}));sys.exit(2)
''')
        self.receipt(); self.assertEqual(host.supervise(self.control,self.project,False),2)
        self.assertEqual(host.load(self.control/'host-result.json')['restart_attempt'],0)

    def test_manual_stop_marker_prevents_launch(self):
        self.receipt();host.atomic(self.control/'STOP','stop')
        with self.assertRaisesRegex(host.Blocked,'STOP marker'):host.supervise(self.control,self.project,False)
        self.assertFalse((self.control/'STATE.json').exists())

    def test_waits_for_orphan_controller_lease(self):
        lock = self.control/'controller.lock'
        code = 'import fcntl,os,sys,time; fd=os.open(sys.argv[1],os.O_CREAT|os.O_RDWR,0o600); fcntl.flock(fd,fcntl.LOCK_EX); print("locked",flush=True); time.sleep(.6)'
        proc = subprocess.Popen([sys.executable,'-c',code,str(lock)],stdout=subprocess.PIPE)
        try:
            self.assertEqual(proc.stdout.readline(),b'locked\n')
            start=time.monotonic(); self.assertTrue(host.wait_controller_release(self.control,time.time()+5))
            self.assertGreater(time.monotonic()-start,.3)
        finally:
            proc.wait(timeout=5);proc.stdout.close()

    def test_failed_smoke_revokes_receipt(self):
        d=self.receipt()
        with patch.object(host.subprocess,'run',return_value=subprocess.CompletedProcess([],2)):
            with self.assertRaises(host.Blocked):host.smoke(self.control,d)
        self.assertFalse((self.control/'live-smoke.json').exists())

    def test_api_key_requires_different_authorization(self):
        self.mock.stop()
        try:
            with patch.object(host.shutil,'which',return_value='/fixture/codex'),patch.dict(os.environ,{'OPENAI_API_KEY':'fixture'}):
                with self.assertRaisesRegex(host.Blocked,'API-key'):host.auth(self.config)
        finally:self.mock.start()

    def test_unrecognized_auth_fails_closed(self):
        self.mock.stop()
        try:
            with patch.object(host.shutil,'which',return_value='/fixture/codex'),patch.dict(os.environ,{},clear=True),patch.object(host,'run',return_value=subprocess.CompletedProcess([],0,b'Logged in using API key',b'')):
                with self.assertRaisesRegex(host.Blocked,'authentication'):host.auth(self.config)
        finally:self.mock.start()

if __name__=='__main__':unittest.main(verbosity=2)
