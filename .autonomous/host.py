#!/usr/bin/env python3
"""Operator-owned launcher for a real, authenticated Codex host.
No credentials are copied, provisioned, or printed. No remote push by default.
"""
import argparse
import fcntl
import hashlib
import json
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import time

from controller import atomic, load, digest

ROOT = pathlib.Path(__file__).resolve().parent
API_ENV = ('OPENAI_API_KEY', 'CODEX_API_KEY', 'OPENAI_ADMIN_KEY')
TERMINAL = {'verified', 'blocked', 'budget_exhausted', 'stopped', 'manual_stop'}


class Blocked(RuntimeError):
    pass


def run(argv, cwd=None, timeout=30):
    # Do not relay arbitrary stdout/stderr (may contain credentials).
    return subprocess.run(argv, cwd=cwd, stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          timeout=timeout, check=False)


def git(project, *args):
    result = run(['git', '-C', str(project), *args])
    if result.returncode:
        raise Blocked('Git operation failed: ' + args[0])
    return result.stdout


def auth(config):
    argv = config['agent']['argv']
    exe = shutil.which(argv[0])
    if not exe:
        raise Blocked('Configured coding agent executable is missing.')
    if pathlib.Path(exe).name != 'codex':
        raise Blocked('This host profile requires the Codex CLI; fixture adapters are not live agents.')
    if any(os.environ.get(k) for k in API_ENV):
        raise Blocked('API-key environment detected. This profile authorizes ChatGPT login only.')
    if argv[1:] != ['exec', '--json', '--sandbox', 'workspace-write', '-']:
        raise Blocked('Review the Codex argv; this launcher requires the restricted workspace-write profile.')
    check = run([exe, 'login', 'status'])
    # Status output can contain account info. Classify in memory, never log it.
    output = (check.stdout + check.stderr).decode('utf-8', errors='replace').lower()
    if check.returncode or 'logged in using chatgpt' not in output:
        raise Blocked('Codex ChatGPT authentication is absent or could not be confirmed.')
    version = run([exe, '--version'])
    if version.returncode:
        raise Blocked('Cannot verify the installed Codex version.')
    return {'executable': str(pathlib.Path(exe).resolve()),
            'version_sha256': hashlib.sha256(version.stdout + version.stderr).hexdigest(),
            'auth_mode': 'chatgpt'}


def identity(control, config, agent):
    # A changed executable, controller or policy requires a fresh live smoke.
    files = ['controller.py', 'smoke_real.py', 'host.py']
    return digest({'config': config, 'agent': agent,
                   'files': {f: hashlib.sha256((control/f).read_bytes()).hexdigest() for f in files}})


def preflight(control, project, resume=False, require_tools=False):
    config = load(control/'CONFIG.json')
    if project == control or control.is_relative_to(project):
        raise Blocked('Copy .autonomous outside the project before running it.')
    if not project.is_dir():
        raise Blocked('Local project checkout does not exist.')
    top = pathlib.Path(os.fsdecode(git(project, 'rev-parse', '--show-toplevel')).strip()).resolve()
    if top != project:
        raise Blocked('Use the exact repository root.')
    state = load(control/'STATE.json') if (control/'STATE.json').exists() else {}
    initialized = bool(state and state.get('status') != 'not_started')
    if initialized:
        if not resume:
            raise Blocked('Run already initialized; use resume, not start.')
        if state.get('project') != str(project) or state.get('config_hash') != digest(config):
            raise Blocked('Saved project or immutable configuration differs.')
        if state.get('deadline', 0) <= time.time():
            raise Blocked('Saved execution deadline has expired. No budget is silently reset.')
    elif resume:
        raise Blocked('No initialized run to resume; use start.')
    elif git(project, 'status', '--porcelain', '--untracked-files=normal').strip():
        raise Blocked('Use a clean dedicated worktree; existing changes are preserved.')
    if config.get('duration_seconds', 0) > 21600:
        raise Blocked('Initial authorization is limited to six hours.')
    agent = auth(config)
    missing = sorted({command for gate in config['checks'] for command in
                      ([gate['argv'][0]] if 'argv' in gate else []) + gate.get('requires_executables', [])
                      if not shutil.which(command)})
    if require_tools and missing:
        raise Blocked('Required verifier executables missing: ' + ', '.join(missing))
    return {'agent': agent, 'identity': identity(control, config, agent),
            'head': git(project, 'rev-parse', 'HEAD').decode().strip(),
            'missing_verifiers': missing, 'project': str(project), 'budget_seconds': config['duration_seconds']}


def smoke(control, details):
    receipt = control/'live-smoke.json'
    # Never retain a successful receipt for a subsequent failed smoke attempt.
    receipt.unlink(missing_ok=True)
    result = subprocess.run([sys.executable, str(control/'smoke_real.py'), '--control', str(control)])
    if result.returncode:
        raise Blocked('Two actual agent sessions did not pass the continuation smoke test.')
    atomic(receipt, {'identity': details['identity'], 'passed': True, 'at': time.time()})


def check_receipt(control, details):
    p = control/'live-smoke.json'
    receipt = load(p) if p.is_file() else {}
    if receipt.get('passed') is not True or receipt.get('identity') != details['identity']:
        raise Blocked('Run live-smoke first using this exact CLI and controller configuration.')


def lease(control):
    fd = os.open(control/'host.lock', os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(fd)
        raise Blocked('Another host launcher holds the lease.')
    return fd


def wait_controller_release(control, deadline):
    """A surviving worker can retain the controller flock during cleanup."""
    until = min(time.time() + 20, deadline)
    while time.time() < until and not (control/'STOP').exists():
        fd = os.open(control/'controller.lock', os.O_CREAT | os.O_RDWR, 0o600)
        try:
            try: fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError: pass
            else: return True
        finally: os.close(fd)
        time.sleep(.2)
    return False


def supervise(control, project, resume, inherited_fd=None):
    """Restart an abnormally ended controller, never a terminal/blocked run.
    A detached host process owns the launcher lease throughout. Controller
    and worker leases additionally protect the workspace during recovery.
    """
    fd = lease(control) if inherited_fd is None else inherited_fd
    if os.fstat(fd).st_ino != (control/"host.lock").stat().st_ino:
        os.close(fd)
        raise Blocked("Invalid inherited host lease.")
    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    child = None
    stopping = False
    def stop(*_):
        nonlocal stopping
        stopping = True
        atomic(control/'STOP', 'host stop requested\n')
        if child and child.poll() is None:
            child.terminate()
    old = {s: signal.signal(s, stop) for s in (signal.SIGINT, signal.SIGTERM)}
    try:
        details = preflight(control, project, resume)
        check_receipt(control, details)
        if resume:
            (control/'STOP').unlink(missing_ok=True)
        elif (control/'STOP').exists():
            raise Blocked('STOP marker present; review before starting a new run.')
        for attempt in range(4):
            if stopping or (control/'STOP').exists():
                return 2
            # Recheck login before restart; never retry failed authorization.
            check_receipt(control, {'identity': identity(control, load(control/'CONFIG.json'), auth(load(control/'CONFIG.json')))})
            # Host owns explicit STOP clearing. Calling controller resume here
            # would erase a newer stop request arriving during startup.
            command = 'run'
            child = subprocess.Popen([sys.executable, str(control/'controller.py'), '--control', str(control),
                                      '--project', str(project), command])
            rc = child.wait()
            child = None
            state = load(control/'STATE.json') if (control/'STATE.json').exists() else {}
            atomic(control/'host-result.json', {'at': time.time(), 'controller_exit': rc,
                  'status': state.get('status', 'not_started'), 'sessions': state.get('sessions', 0),
                  'restart_attempt': attempt})
            if stopping or (control/'STOP').exists() or state.get('status') in TERMINAL or rc in (0, 2):
                return rc if rc >= 0 else 2
            # Only unexpected process death is retried; a controlled error
            # (including invalid configuration) requires operator review.
            if rc >= 0 or state.get('deadline', 0) <= time.time():
                return 3
            if not wait_controller_release(control, state['deadline']):
                return 2
            until = time.monotonic() + min(2 ** attempt, max(0, state['deadline'] - time.time()))
            while time.monotonic() < until:
                if stopping or (control/'STOP').exists():
                    return 2
                time.sleep(0.2)
        return 3
    finally:
        for sig, handler in old.items():
            signal.signal(sig, handler)
        os.close(fd)


def status(control):
    state = load(control/'STATE.json') if (control/'STATE.json').exists() else {'status': 'not_started'}
    try:
        fd = lease(control)
    except Blocked:
        active = True
    else:
        os.close(fd)
        active = False
    print(json.dumps({'host_supervisor_active': active, 'status': state.get('status'),
                      'sessions': state.get('sessions', 0),
                      'remaining_seconds': max(0, int(state.get('deadline', 0)-time.time())),
                      'last_result': state.get('last_result'),
                      'live_smoke_receipt': (control/'live-smoke.json').is_file()}, indent=2))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--control', type=pathlib.Path, default=ROOT)
    p.add_argument('--project', type=pathlib.Path)
    p.add_argument('command', choices=['doctor', 'live-smoke', 'start', 'resume', 'status', 'stop'])
    p.add_argument('--detach', action='store_true', help='Run on an already durable, awake host independent of this terminal')
    p.add_argument('--require-verifiers', action='store_true')
    p.add_argument('--_lease-fd', type=int, help=argparse.SUPPRESS)
    a = p.parse_args(); control = a.control.resolve()
    if a.command == 'status':
        status(control); return 0
    if a.command == 'stop':
        atomic(control/'STOP', 'operator stop requested\n'); return 0
    if not a.project:
        p.error('--project is required')
    project = a.project.resolve()
    try:
        # doctor reports the raw prerequisite state without starting the budget.
        if a._lease_fd is not None:
            if a.command not in ('start', 'resume') or a.detach:
                raise Blocked('Invalid internal launch arguments.')
            return supervise(control, project, a.command == 'resume', a._lease_fd)
        if a.command == 'doctor':
            config = load(control/'CONFIG.json')
            print(json.dumps({'platform': sys.platform, 'project_exists': project.is_dir(),
                              'git_installed': bool(shutil.which('git')),
                              'agent_installed': bool(shutil.which(config['agent']['argv'][0])),
                              'api_key_environment_present': any(os.environ.get(k) for k in API_ENV),
                              'duration_seconds': config['duration_seconds']}, indent=2))
        saved = load(control/'STATE.json') if (control/'STATE.json').exists() else {}
        existing = bool(saved and saved.get('status') != 'not_started')
        resuming = a.command == 'resume' or (a.command in ('doctor', 'live-smoke') and existing)
        details = preflight(control, project, resuming, a.require_verifiers)
        if a.command == 'doctor':
            print(json.dumps(details, indent=2)); return 0
        if a.command == 'live-smoke':
            fd = lease(control)
            try: smoke(control, details)
            finally: os.close(fd)
            print('Live two-session continuation verified.'); return 0
        check_receipt(control, details)
        if a.detach:
            # Acquire before spawning; the child inherits this exact open file
            # description, not a PID or an unrelated process's lease.
            fd = lease(control)
            try:
                (control/'logs').mkdir(exist_ok=True)
                with open(control/'logs'/'host.log', 'ab', buffering=0) as log:
                    child = subprocess.Popen([sys.executable, str(pathlib.Path(__file__).resolve()),
                        '--control', str(control), '--project', str(project), a.command,
                        '--_lease-fd', str(fd)], cwd=control, stdin=subprocess.DEVNULL,
                        stdout=log, stderr=log, start_new_session=True, pass_fds=(fd,))
            finally:
                os.close(fd)
            time.sleep(.5)
            if child.poll() is not None:
                raise Blocked('Detached supervisor exited; inspect logs/host.log.')
            print('Detached supervisor launched; inspect status/logs for actual agent progress.')
            return 0
        return supervise(control, project, a.command == 'resume')
    except (Blocked, OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        print('BLOCKED: ' + (str(exc) if isinstance(exc, Blocked) else type(exc).__name__), file=sys.stderr)
        return 2


if __name__ == '__main__':
    sys.exit(main())
