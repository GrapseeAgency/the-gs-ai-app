#!/usr/bin/env python3
"""External, bounded process controller. Python 3.10+, POSIX; no dependencies."""
import argparse
import contextlib
import datetime as dt
import fcntl
import hashlib
import json
import math
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent
STOP = False
TERMINAL = {'verified', 'budget_exhausted', 'blocked', 'stopped', 'failed'}


def now():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def atomic(path, obj):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    data = (json.dumps(obj, indent=2, ensure_ascii=False) + '\n') if not isinstance(obj, str) else obj
    fd, temp = tempfile.mkstemp(prefix='.tmp-', dir=path.parent)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp, path)
        fd = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    finally:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(temp)


def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True).encode()).hexdigest()


def append(path, line):
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600), 'a', encoding='utf-8') as f:
        f.write(line + '\n')
        f.flush()
        os.fsync(f.fileno())


def safe_id(value):
    return isinstance(value, str) and bool(re.fullmatch(r'[A-Za-z0-9_.-]{1,80}', value))


def bounded_text(value, limit=1000):
    """Untrusted report text: conservative scrubbing, not a secret detector."""
    s = str(value)[:limit]
    s = re.sub(r'(?i)(bearer\s+|(?:api[_ -]?key|token|password|secret)\s*[:=]\s*)[^\s,;]+', r'\1[REDACTED]', s)
    s = re.sub(r'\b(?:sk-[A-Za-z0-9_-]{10,}|gh[pousr]_[A-Za-z0-9_]{10,}|github_pat_[A-Za-z0-9_]{10,})\b', '[REDACTED]', s)
    return s.replace('\x00', '')


# Retain actionable failure evidence without persisting arbitrary stdout,
# shell arguments, HTTP bodies, prompts, or exception text that may contain secrets.
# The vocabulary is deliberately closed; only safe source locations are retained.
def diagnostic(line, cwd, stream='stdout'):
    origin = 'stderr' if stream == 'stderr' else 'command_output'
    text = line.decode('utf-8', errors='replace')[:16384]
    try:
        event = json.loads(text)
        if isinstance(event, dict):
            if event.get('type') not in {'error', 'turn.failed', 'item.completed'}:
                return None
            if event.get('type') == 'item.completed':
                origin = 'command_output'
                item = event.get('item', {})
                if not isinstance(item, dict) or item.get('type') != 'command_execution' or not item.get('exit_code'):
                    return None
                text = str(item.get('aggregated_output', ''))[:16384]
            else:
                origin = 'agent_event'
                detail = event.get('error', event.get('message', ''))
                text = str(detail.get('message', '')) if isinstance(detail, dict) else str(detail)
    except (ValueError, TypeError):
        pass
    patterns = (
        ('context_exhausted', r'context (?:window|length|limit|exhausted)|maximum context|context_length_exceeded'),
        ('rate_limited', r'rate.?limit|too many requests|(?:http|status(?: code)?)[ :]+429\b'),
        ('authentication_failed', r'not logged in|authentication (?:failed|required)|invalid api key|unauthorized|(?:http|status(?: code)?)[ :]+401\b'),
        ('permission_denied', r'permission denied|access denied|sandbox denied|(?:http|status(?: code)?)[ :]+403\b'),
        ('tool_missing', r'command not found|no such file or directory|executable not found'),
        ('network_failure', r'connection (?:refused|reset|timed out)|network unreachable|could not resolve host'),
        ('unresolved_symbol', r'unresolved reference|cannot find (?:symbol|type|.+ in scope)|use of undeclared identifier'),
        ('type_mismatch', r'type mismatch|cannot convert value|incompatible types|argument type mismatch'),
        ('test_failure', r'assertion(?:error| failed)|tests? failed|failing tests|failed assertion'),
        ('compile_error', r'compilation failed|compiler error|(?:^|\s)error:'),
        ('dependency_failure', r'could not (?:resolve|find) (?:all |dependency)|dependency resolution|failed to resolve package'),
    )
    category = next((name for name, pattern in patterns if re.search(pattern, text, re.I)), None)
    if category is None:
        return None
    result = {'category':category, 'origin':origin}
    # A relative, existing source file and numeric location are safe to retain;
    # don't persist full paths or arbitrary compiler messages.
    for match in re.finditer(r'(?:file://)?([A-Za-z0-9_./-]+\.(?:kt|kts|swift|java|py|ts|tsx|rs|c|cpp|h)):(\d+)(?::(\d+))?', text):
        raw, lineno, column = match.groups()
        try:
            path = (pathlib.Path(cwd) / raw).resolve()
            rel = path.relative_to(pathlib.Path(cwd).resolve())
            if path.is_file():
                result.update(source=str(rel), line=int(lineno))
                if column: result['column'] = int(column)
                break
        except (OSError, ValueError):
            continue
    return result


def git(project, *args):
    return subprocess.check_output(['git', '-C', str(project), *args], stderr=subprocess.DEVNULL, timeout=30)


def snapshot(project):
    """Hash tracked and untracked nonignored files, not just agent claims."""
    head = git(project, 'rev-parse', 'HEAD').decode().strip()
    paths = set(git(project, 'ls-files', '-z', '--cached', '--others', '--exclude-standard').split(b'\0'))
    h = hashlib.sha256(head.encode())
    for raw in sorted(paths - {b''}):
        name = os.fsdecode(raw)
        if name == '.autonomous/inbox.json':
            continue
        p = project / name
        h.update(raw + b'\0')
        if p.is_symlink():
            h.update(b'L' + os.fsencode(os.readlink(p)))
        elif p.is_file():
            if not p.resolve().is_relative_to(project):
                raise ValueError('Tracked path resolves outside worktree: '+name)
            h.update(b'F')
            with p.open('rb') as f:
                for chunk in iter(lambda: f.read(1024 * 1024), b''):
                    h.update(chunk)
        elif not p.exists():
            h.update(b'D')
        else:
            h.update(b'O')
    return {'head': head, 'fingerprint': h.hexdigest()}


def changed_paths(project, baseline):
    files = set(git(project, 'diff', '--name-only', '-z', '--no-renames', baseline, '--').split(b'\0'))
    files.update(git(project, 'ls-files', '--others', '--exclude-standard', '-z').split(b'\0'))
    return sorted(os.fsdecode(x) for x in files if x and x != b'.autonomous/inbox.json')


def group_usage(pgid):
    """Best-effort process-group RSS and cumulative CPU (Linux /proc or ps)."""
    rss, cpu = 0, 0.0
    if sys.platform.startswith('linux'):
        hz, page = os.sysconf('SC_CLK_TCK'), os.sysconf('SC_PAGE_SIZE')
        for p in pathlib.Path('/proc').iterdir():
            if not p.name.isdigit():
                continue
            try:
                fields = (p / 'stat').read_text().rsplit(')', 1)[1].split()
                if int(fields[2]) == pgid:
                    cpu += (int(fields[11]) + int(fields[12])) / hz
                    rss += max(0, int(fields[21])) * page
            except (OSError, ValueError, IndexError):
                continue
        return rss, cpu
    # macOS: ps provides process group, RSS in KiB, and accumulated CPU time.
    out = subprocess.check_output(['ps', '-axo', 'pgid=,rss=,time='], timeout=5, text=True)
    for line in out.splitlines():
        group, mem, duration = line.split()
        if int(group) == pgid:
            rss += int(mem) * 1024
            seconds = 0.0
            for part in duration.replace('-', ':').split(':'):
                seconds = seconds * 60 + float(part)
            cpu += seconds
    return rss, cpu


def group_has_live_members(pgid):
    """Ignore exited zombies, but do not mistake live group members for exit."""
    if sys.platform.startswith('linux'):
        for p in pathlib.Path('/proc').iterdir():
            if not p.name.isdigit(): continue
            try:
                fields = (p/'stat').read_text().rsplit(')',1)[1].split()
                if int(fields[2]) == pgid and fields[0] not in {'Z','X'}:
                    return True
            except (OSError, ValueError, IndexError):
                continue
        return False
    out = subprocess.check_output(['ps','-axo','pgid=,stat='], text=True, timeout=5)
    return any(int(group)==pgid and not status.startswith('Z') for group,status in (line.split() for line in out.splitlines()))


def wait_group_exit(pgid, timeout=5):
    until = time.monotonic()+timeout
    while group_has_live_members(pgid):
        if time.monotonic() >= until:
            raise RuntimeError('Supervisor group has surviving processes; preserve checkpoint and inspect host before resuming.')
        time.sleep(.05)


def kill_group(pgid, sig):
    with contextlib.suppress(ProcessLookupError):
        os.killpg(pgid, sig)


def worker(spec_path):
    """Separate supervisor owns a process group and survives parent death long
    enough to terminate descendants. The inherited flock prevents overlap."""
    spec = load(spec_path)
    group = os.getpgrp()
    parent = spec['parent']
    started = time.monotonic()
    reason = 'exit'
    peak = 0
    cpu_peak = 0.0
    usage_tokens = 0
    input_tokens = output_tokens = 0
    usage_seen = False
    event_count = 0
    error_hashes = []
    diagnostics = []
    turn_failed = False
    last_activity = started
    last_cpu_activity = 0.0
    child = None
    out = pathlib.Path(spec['result'])
    output_digest = hashlib.sha256()
    # Worker ignores TERM to finish its own final record; child resets handlers.
    interrupted = False
    def interrupt(*_):
        nonlocal interrupted
        interrupted = True
    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGINT, interrupt)
    try:
        import selectors
        if os.getppid() != parent or time.time() >= spec['deadline']:
            raise OSError('Controller already gone or budget expired')
        with open(spec['prompt'], 'rb') if spec.get('prompt') else open(os.devnull, 'rb') as inp:
            child = subprocess.Popen(spec['argv'], cwd=spec['cwd'], stdin=inp,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, close_fds=True)
            selector = selectors.DefaultSelector()
            buffers = {}
            for name, stream in [('stdout', child.stdout), ('stderr', child.stderr)]:
                os.set_blocking(stream.fileno(), False)
                selector.register(stream, selectors.EVENT_READ, name)
                buffers[name] = b''
            def line_event(name, line):
                nonlocal usage_tokens, input_tokens, output_tokens, usage_seen, event_count, turn_failed
                finding = diagnostic(line, spec['cwd'], name)
                if finding and finding not in diagnostics and len(diagnostics) < 30:
                    diagnostics.append(finding)
                output_digest.update(line + b'\n')
                event_count += 1
                if name == 'stderr':
                    error_hashes.append(hashlib.sha256(line).hexdigest()[:16])
                    del error_hashes[:-8]
                    return
                try:
                    event = json.loads(line)
                    if not isinstance(event, dict):
                        return
                    if event.get('type') == 'turn.completed' and isinstance(event.get('usage'), dict):
                        u = event['usage']
                        a, b = u.get('input_tokens'), u.get('output_tokens')
                        if type(a) is int and type(b) is int and a >= 0 and b >= 0:
                            usage_seen = True
                            input_tokens += a
                            output_tokens += b
                            usage_tokens += a+b
                    if event.get('type') in {'error', 'turn.failed'}:
                        if event.get('type') == 'turn.failed': turn_failed = True
                        error_hashes.append(hashlib.sha256(line).hexdigest()[:16])
                        del error_hashes[:-8]
                except (ValueError, UnicodeError):
                    pass
            while child.poll() is None or selector.get_map():
                t = time.monotonic()
                if interrupted or pathlib.Path(spec['stop']).exists():
                    reason = 'manual_stop'; break
                if os.getppid() != parent:
                    reason = 'controller_lost'; break
                if t-started >= spec['timeout'] or time.time() >= spec['deadline']:
                    reason = 'timeout'; break
                rss, cpu = group_usage(group)
                peak, cpu_peak = max(peak, rss), max(cpu_peak, cpu)
                # A silent compiler or profiler may be productive. Only the
                # idle watchdog is extended; session and total deadlines stay hard.
                if cpu >= last_cpu_activity + 0.25:
                    last_cpu_activity = cpu
                    last_activity = t
                elif cpu < last_cpu_activity:
                    last_cpu_activity = cpu
                if t-last_activity >= spec['idle_timeout']:
                    reason = 'idle_timeout'; break
                if spec['max_rss_mb'] and rss > spec['max_rss_mb']*1024*1024:
                    reason = 'memory_limit'; break
                if spec['max_cpu_seconds'] and cpu > spec['max_cpu_seconds']:
                    reason = 'cpu_limit'; break
                if spec.get('token_remaining') is not None and usage_tokens >= spec['token_remaining']:
                    reason = 'token_limit'; break
                if spec.get('cost_remaining') is not None and (input_tokens*spec['input_price']+output_tokens*spec['output_price'])/1e6 >= spec['cost_remaining']:
                    reason = 'cost_limit'; break
                for key, _ in selector.select(0.25):
                    data = os.read(key.fd, 65536)
                    if not data:
                        selector.unregister(key.fileobj)
                        if buffers[key.data]:
                            line_event(key.data, buffers[key.data])
                        buffers[key.data] = b''
                        continue
                    last_activity = time.monotonic()
                    buf = buffers[key.data] + data
                    lines = buf.split(b'\n')
                    buffers[key.data] = lines.pop()[-262144:]
                    for line in lines:
                        line_event(key.data, line)
            selector.close()
            if reason == 'exit' and turn_failed:
                reason = 'agent_turn_failed'
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        reason = 'launch_or_monitor_error'
        error_hashes.append(digest([type(exc).__name__, getattr(exc, 'errno', None)]))
    finally:
        # Always signal the whole group (including exited parent's lingering
        # descendants). The supervisor catches TERM, records, then exits.
        kill_group(group, signal.SIGTERM)
        if child is not None:
            try:
                child.wait(timeout=3)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait(timeout=3)
        atomic(out, {'reason': reason, 'exit_code': child.returncode if child else None,
            'duration_seconds': round(time.monotonic()-started, 3), 'peak_rss_bytes': peak,
            'peak_group_cpu_seconds': round(cpu_peak, 3), 'usage_seen': usage_seen,
            'input_tokens': input_tokens, 'output_tokens': output_tokens,
            'tokens': usage_tokens, 'events': event_count, 'error_fingerprints': error_hashes,
            'output_sha256': output_digest.hexdigest(), 'diagnostics': diagnostics})
        # SIGKILL stragglers in the same process group, including this worker.
        # Parent trusts the atomic result, never the worker's exit status.
        kill_group(group, signal.SIGKILL)


class Controller:
    def __init__(self, control, project):
        self.dir = control.resolve()
        self.project = project.resolve()
        if self.dir == self.project or self.dir.is_relative_to(self.project):
            raise ValueError('Keep the trusted controller directory outside the agent workspace.')
        self.dir.mkdir(parents=True, exist_ok=True)
        (self.dir / 'logs').mkdir(exist_ok=True)
        self.config = load(self.dir / 'CONFIG.json')
        self.validate_config()
        self.state_path = self.dir / 'STATE.json'
        self.tasks_path = self.dir / 'TASKS.json'
        self.stop_file = self.dir / 'STOP'
        self.lock_fd = None
        self.state = None
        self.tasks = None

    def validate_config(self):
        c = self.config
        for k in ('duration_seconds','session_seconds','idle_seconds','verification_seconds','max_sessions','max_retries','max_no_progress','max_rss_mb','max_cpu_seconds'):
            if type(c[k]) is not int or c[k] < (0 if k in ('max_rss_mb','max_cpu_seconds') else 1):
                raise ValueError(f'Invalid limit: {k}')
        if c.get('concurrent_sessions') != 1:
            raise ValueError('Only one writer is supported.')
        for k in ('token_budget','cost_budget_usd','input_usd_per_million','output_usd_per_million','max_total_cpu_seconds'):
            v = c.get(k)
            if v is not None and (type(v) not in (int,float) or not math.isfinite(v) or v < 0):
                raise ValueError(f'Invalid budget: {k}')
        if c.get('cost_budget_usd') is not None and any(c.get(k) is None for k in ('input_usd_per_million','output_usd_per_million')):
            raise ValueError('Cost budget requires explicit conservative token prices.')
        checks = c['checks']
        ids = [x['id'] for x in checks]
        if not ids or len(ids) != len(set(ids)) or not all(safe_id(x) for x in ids):
            raise ValueError('Required independent verification checks must have unique IDs.')
        for x in [c['agent']] + checks:
            if 'argv' in x and (not isinstance(x['argv'],list) or not x['argv'] or not all(isinstance(a,str) and a for a in x['argv'])):
                raise ValueError('Commands must be nonempty argv lists, never shell strings.')
            if 'argv' not in x and x.get('kind') != 'review':
                raise ValueError('Missing executable command.')
        auth = c['agent'].get('auth_check_argv')
        if auth is not None and (not isinstance(auth,list) or not auth or not all(isinstance(a,str) and a for a in auth)):
            raise ValueError('Authentication check must be a nonempty argv list.')
        if any(x in ' '.join(c['agent']['argv']) for x in ('--dangerously-bypass-approvals-and-sandbox','danger-full-access','--yolo')):
            raise ValueError('Unsafe agent permission flags are not allowed.')

    def log(self, kind, **data):
        append(self.dir/'logs'/'events.jsonl', json.dumps({'at': now(),'kind': kind, **data}, ensure_ascii=False))

    def save(self):
        atomic(self.state_path, self.state)
        atomic(self.tasks_path, self.tasks)
        self.checkpoint()

    def checkpoint(self):
        outstanding = [t for t in self.tasks if t['status'] != 'verified']
        atomic(self.dir/'CHECKPOINT.md', '# Continuation\n\n'+json.dumps({
            'status': self.state['status'], 'project': str(self.project), 'baseline':self.state['baseline'],
            'snapshot': self.state.get('snapshot'), 'sessions':self.state['sessions'],
            'remaining_seconds': max(0,int(self.state['deadline']-time.time())),
            'last_result':self.state.get('last_result'), 'next':outstanding[0] if outstanding else None,
            'outstanding':outstanding, 'verified':[t['id'] for t in self.tasks if t['status']=='verified']},indent=2)+'\n')

    def acquire(self):
        self.lock_fd = os.open(self.dir/'controller.lock', os.O_CREAT | os.O_RDWR, 0o600)
        try:
            fcntl.flock(self.lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            os.close(self.lock_fd)
            self.lock_fd = None
            raise RuntimeError('Another controller or recovering supervisor holds the lease.')
        # Repository-wide lease: prevents overlapping controllers even when
        # launched with different external control directories.
        gitdir = pathlib.Path(os.fsdecode(git(self.project,'rev-parse','--absolute-git-dir')).strip())
        self.repo_fd = os.open(gitdir/'autonomous.lock', os.O_CREAT | os.O_RDWR, 0o600)
        try:
            fcntl.flock(self.repo_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            os.close(self.repo_fd)
            self.repo_fd = None
            raise RuntimeError('Another controller owns this worktree.')

    def init_or_load(self):
        initial = load(self.state_path) if self.state_path.exists() else None
        if initial is not None and initial.get('status') != 'not_started':
            self.state = initial
            if self.state['schema'] != 1 or self.state['project'] != str(self.project) or self.state['config_hash'] != digest(self.config):
                raise ValueError('State/config/project mismatch; preserve state and review before resuming.')
            # TASKS are stored authoritatively inside the atomic state; the
            # separately required TASKS.json is a regenerated readable mirror.
            self.tasks = self.state['tasks']
            self.log('resume', previous_status=self.state['status'])
        else:
            if git(self.project,'status','--porcelain','--untracked-files=normal').strip():
                raise RuntimeError('Start in a clean dedicated worktree; existing work is not modified.')
            self.tasks = load(self.tasks_path)
            self.validate_tasks(self.tasks)
            self.state = {'schema':1,'project':str(self.project),'config_hash':digest(self.config),
                'baseline':snapshot(self.project)['head'],'deadline':time.time()+self.config['duration_seconds'],
                'status':'initialized','sessions':0,'tokens':0,'estimated_cost_usd':0.0,'no_progress':0,
                'cpu_seconds_used':0.0,
                'failure_counts':{},'tasks':self.tasks,'active':None,'checks':{},'snapshot':snapshot(self.project)}
            self.save()
        self.validate_tasks(self.tasks)
        if self.state.get('active'):
            self.recover_active()
        # A pass is valid only for current source contents, not a stale state.
        if self.state['status'] == 'verified' and snapshot(self.project) != self.state['snapshot']:
            self.state['status'] = 'initialized'
            self.state['checks'] = {}

    def validate_tasks(self, tasks):
        check_ids = {x['id'] for x in self.config['checks']}
        ids = set()
        for t in tasks:
            if not safe_id(t['id']) or t['id'] in ids or not isinstance(t['title'],str) or not t['checks'] or not set(t['checks']) <= check_ids:
                raise ValueError('Invalid task ID or acceptance check reference.')
            ids.add(t['id'])
            if t['status'] not in {'open','verified','blocked'} or type(t['priority']) is not int:
                raise ValueError('Invalid task status or priority.')
            t.setdefault('attempts',0)
        graph = {t['id']:set(t.get('depends_on',[])) for t in tasks}
        for ident, deps in graph.items():
            if not deps <= ids - {ident}:
                raise ValueError('Invalid task dependency.')
        pending = dict(graph)
        while pending:
            leaves = {k for k,v in pending.items() if not v}
            if not leaves: raise ValueError('Cyclic task dependencies.')
            pending = {k:v-leaves for k,v in pending.items() if k not in leaves}

    def recover_active(self):
        a = self.state['active']
        if a.get('worker_pid'):
            # We own the worktree lease again; if a group remains, do not
            # kill a potentially reused PID on resume or launch another writer.
            wait_group_exit(a['worker_pid'])
        result = pathlib.Path(a['result'])
        if result.exists():
            self.consume_result(load(result), a['kind'], a['id'])
        else:
            self.log('interrupted_without_result', id=a['id'])
            append(self.dir/'ERRORS.md', f'\n- {now()} interrupted before a durable result: {a["id"]}.')
            if a['kind']=='agent' and self.metered():
                self.state['usage_unknown'] = True
        if a.get('prompt'):
            with contextlib.suppress(FileNotFoundError):pathlib.Path(a['prompt']).unlink()
        self.state['active'] = None
        self.save()

    def metered(self):
        return self.config.get('token_budget') is not None or self.config.get('cost_budget_usd') is not None

    def consume_result(self, result, kind, ident):
        self.log('process_result', role=kind, id=ident, result=result)
        self.state['last_result'] = {'kind':kind,'id':ident,**result}
        self.state['cpu_seconds_used'] = self.state.get('cpu_seconds_used',0)+result.get('peak_group_cpu_seconds',0)
        if kind == 'agent':
            self.state['tokens'] += result['tokens']
            self.state['estimated_cost_usd'] += (result['input_tokens']*(self.config.get('input_usd_per_million') or 0)+result['output_tokens']*(self.config.get('output_usd_per_million') or 0))/1e6
            if self.metered() and (not result['usage_seen'] or result['reason']!='exit' or result['exit_code']!=0):
                self.state['usage_unknown'] = True
        if result['reason']!='exit' or result['exit_code']!=0:
            append(self.dir/'ERRORS.md', f'\n- {now()} {kind}/{ident}: {result["reason"]}; exit={result["exit_code"]}; error fingerprints={result["error_fingerprints"]}; diagnostics={json.dumps(result.get("diagnostics", []))}.')

    def remaining(self):
        return max(0,self.state['deadline']-time.time())

    def budget_reason(self):
        if STOP or self.stop_file.exists(): return 'stopped'
        if self.remaining() <= 0: return 'budget_exhausted'
        for key, used in [('token_budget','tokens'),('cost_budget_usd','estimated_cost_usd'),('max_total_cpu_seconds','cpu_seconds_used')]:
            if self.config.get(key) is not None and self.state.get(used,0)>=self.config[key]: return 'budget_exhausted'
        if self.state.get('usage_unknown'): return 'blocked'
        return None

    def process(self, kind, ident, argv, timeout, prompt=None):
        argv=[x.replace('{control}',str(self.dir)).replace('{project}',str(self.project)) for x in argv]
        if not shutil.which(argv[0]):
            result = {'reason':'missing_executable','exit_code':None,'tokens':0,'input_tokens':0,'output_tokens':0,'usage_seen':False,'error_fingerprints':[]}
            self.consume_result(result,kind,ident)
            return result
        stamp = f'{time.time_ns()}-{kind}-{ident}'
        specfile = self.dir/'logs'/f'{stamp}.spec.json'
        outfile = self.dir/'logs'/f'{stamp}.result.json'
        promptfile = None
        if prompt is not None:
            promptfile = self.dir/'logs'/f'{stamp}.prompt.txt'
            atomic(promptfile,prompt)
        spec = {'argv':argv,'cwd':str(self.project),'parent':os.getpid(),'result':str(outfile),
            'prompt':str(promptfile) if promptfile else None,'stop':str(self.stop_file),'deadline':self.state['deadline'],
            'timeout':min(timeout,self.remaining()),'idle_timeout':min(self.config['idle_seconds'],timeout),
            'max_rss_mb':self.config['max_rss_mb'],'max_cpu_seconds':self.config['max_cpu_seconds']}
        total_cpu=self.config.get('max_total_cpu_seconds')
        if total_cpu is not None:
            remaining=max(0,total_cpu-self.state.get('cpu_seconds_used',0))
            spec['max_cpu_seconds']=min(spec['max_cpu_seconds'] or remaining,remaining)
        if kind=='agent':
            for k, limit, used in [('token_remaining','token_budget','tokens'),('cost_remaining','cost_budget_usd','estimated_cost_usd')]:
                spec[k] = None if self.config.get(limit) is None else max(0,self.config[limit]-self.state[used])
            spec.update(input_price=self.config.get('input_usd_per_million') or 0,output_price=self.config.get('output_usd_per_million') or 0)
        atomic(specfile,spec)
        self.state['active'] = {'kind':kind,'id':ident,'result':str(outfile),'prompt':str(promptfile) if promptfile else None}
        self.save()
        self.log('process_started',role=kind,id=ident)
        p = subprocess.Popen([sys.executable,str(pathlib.Path(__file__).resolve()),'_worker',str(specfile)],start_new_session=True,pass_fds=(self.lock_fd,self.repo_fd))
        try:
            self.state['active']['worker_pid'] = p.pid
            self.save()
            while p.poll() is None:
                if STOP:
                    atomic(self.stop_file,'stop requested\n')
                time.sleep(0.15)
        finally:
            # If the supervisor itself is SIGKILLed, its finally block never
            # runs. The parent must still kill surviving same-group descendants
            # BEFORE releasing the worktree lease or launching a replacement.
            kill_group(p.pid, signal.SIGKILL)
            if p.poll() is None:
                p.wait(timeout=5)
            wait_group_exit(p.pid)
        if not outfile.exists():
            self.recover_active()
            return {'reason':'supervisor_lost','exit_code':None,'error_fingerprints':[]}
        result = load(outfile)
        self.consume_result(result,kind,ident)
        if promptfile:
            with contextlib.suppress(FileNotFoundError):promptfile.unlink()
        self.state['active']=None
        self.save()
        return result

    def scope(self):
        bad = [p for p in changed_paths(self.project,self.state['baseline']) if not any(p.startswith(prefix) if prefix.endswith('/') else p==prefix for prefix in self.config['allowed_prefixes']) or (self.project/p).is_symlink() or not (self.project/p).resolve().is_relative_to(self.project)]
        if bad:
            self.log('scope_violation',paths=bad)
            append(self.dir/'ERRORS.md', f'\n- {now()} out-of-scope paths detected; no rollback performed: '+', '.join(bad))
        return not bad

    def verify(self):
        if not self.scope(): return False
        before = snapshot(self.project)
        results = {}
        for gate in self.config['checks']:
            if self.budget_reason(): break
            if gate.get('kind')=='review':
                path=self.dir/f'review-{gate["id"]}.json'
                evidence=load(path) if path.exists() else {}
                ok=evidence.get('fingerprint')==before['fingerprint'] and evidence.get('approved') is True and bool(evidence.get('evidence'))
                result={'reason':'review_approved' if ok else 'review_missing','exit_code':0 if ok else None}
            else:
                missing=[x for x in gate.get('requires_executables',[]) if not shutil.which(x)]
                if missing:
                    result={'reason':'missing_executable','exit_code':None,'missing':missing}
                else:
                    result=self.process('verify',gate['id'],gate['argv'],self.config['verification_seconds'])
                ok=result['reason']=='exit' and result['exit_code']==0
            results[gate['id']]={'passed':ok,'result':result,'fingerprint':before['fingerprint']}
            append(self.dir/'VERIFICATION.md',f'\n- {now()} `{gate["id"]}`: {"PASS" if ok else "NOT VERIFIED"}; {result["reason"]}; exit={result["exit_code"]}; source={before["fingerprint"]}.')
            # Verification is read-only with respect to tracked/nonignored
            # source. Never run another gate on a mutated, untrusted tree.
            if snapshot(self.project) != before or not self.scope():
                self.log('verification_mutation', gate=gate['id'])
                break
        after = snapshot(self.project)
        stable = before==after and self.scope()
        if not stable:
            self.log('verification_changed_source')
            for v in results.values(): v['passed']=False
        self.state['snapshot']=after
        self.state['checks']=results
        # Resolve dependency order independently of the stored queue order.
        for t in self.tasks:
            if t['status']=='verified':t['status']='open'
            if t.get('blocker') in {'missing_executable','review_missing'} and any(results.get(g,{}).get('result',{}).get('reason') not in {'missing_executable','review_missing',None} for g in t['checks']):
                t['status']='open';t.pop('blocker',None)
        verified=set()
        for _ in range(len(self.tasks)):
            for t in self.tasks:
                if all(results.get(g,{}).get('passed',False) for g in t['checks']) and set(t.get('depends_on',[]))<=verified:
                    t['status']='verified';verified.add(t['id'])
        # Corrective tasks are created from independent failed gates, not agent declarations.
        for gate in self.config['checks']:
            g=gate['id']; evidence=results.get(g)
            if not evidence or evidence['passed']: continue
            ident='repair-'+g
            if not any(t['id']==ident for t in self.tasks):
                self.tasks.append({'id':ident,'title':'Resolve verification gate '+g,'priority':100,
                    'checks':[g],'status':'open','attempts':0,'depends_on':[]})
            t=next(t for t in self.tasks if t['id']==ident)
            if evidence['result']['reason'] in {'missing_executable','review_missing'}:
                t['status']='blocked';t['blocker']=evidence['result']['reason']
        self.save()
        return stable and len(results)==len(self.config['checks']) and all(x['passed'] for x in results.values()) and all(t['status']=='verified' for t in self.tasks)

    def ingest(self):
        path=self.project/'.autonomous'/'inbox.json'
        if path.parent.is_symlink():
            self.log('invalid_report',error='symlink_parent');return
        if not path.exists():return
        try:
            if path.is_symlink() or path.stat().st_size>65536: raise ValueError('Unsafe report')
            report=load(path)
            if not isinstance(report,dict):raise ValueError('Invalid report')
            for task in report.get('discoveries',[])[:30]:
                if not isinstance(task,dict) or not safe_id(task.get('id')) or any(t['id']==task['id'] for t in self.tasks):continue
                proposed={'id':task['id'],'title':bounded_text(task.get('title','')),'priority':max(1,min(90,int(task.get('priority',50)))),
                    'checks':task.get('checks',[]),'status':'open','attempts':0,'depends_on':task.get('depends_on',[])}
                try:self.validate_tasks(self.tasks+[proposed])
                except (ValueError,TypeError,KeyError):continue
                self.tasks.append(proposed)
            # No agent report can mark a task verified or modify trusted checks.
            for key, filename in [('findings','MEMORY.md'),('decisions','DECISIONS.md'),('research','RESEARCH.md'),('errors','ERRORS.md')]:
                values=report.get(key,[])
                if isinstance(values,list):
                    for val in values[:20]:append(self.dir/filename,'\n- Agent-reported (not independently verified): '+bounded_text(val))
            for entry in report.get('blocked',[])[:30]:
                if not isinstance(entry,dict):continue
                t=next((x for x in self.tasks if x['id']==entry.get('id')),None)
                if t and t['status']=='open' and entry.get('reason') and entry.get('evidence'):
                    # Advisory only. A claimed blocker cannot remove required
                    # work; independent gates, retry limits and actual missing
                    # prerequisites govern scheduling.
                    t['reported_blocker'] = bounded_text(entry['reason'])
                    append(self.dir/'ERRORS.md','\n- Agent-reported blocker (unverified) '+t['id']+': '+bounded_text(entry['reason'])+'; '+bounded_text(entry['evidence']))
            self.log('report_ingested',claimed_done=bool(report.get('done')))
        except (ValueError,TypeError,KeyError,OSError) as e:
            self.log('invalid_report',error=type(e).__name__)
        finally:
            if path.is_file() and not path.is_symlink():path.unlink()

    def choose(self):
        good={t['id'] for t in self.tasks if t['status']=='verified'}
        external={'missing_executable','review_missing'}
        candidates=[t for t in self.tasks if t['status']=='open' and set(t.get('depends_on',[]))<=good and t['attempts']<self.config['max_retries'] and any(not self.state['checks'].get(g,{}).get('passed',False) and self.state['checks'].get(g,{}).get('result',{}).get('reason') not in external for g in t['checks'])]
        # Tasks whose only remaining gates require an external tool/reviewer are
        # blocked, but unrelated source work is still eligible.
        candidates.sort(key=lambda t:(-t['priority'],t['attempts'],t['id']))
        return candidates[0] if candidates else None

    def prompt(self, task):
        pieces=[]
        for f in ['OBJECTIVES.md','AGENTS.md','MEMORY.md','DECISIONS.md','RESEARCH.md','ERRORS.md','VERIFICATION.md','CHECKPOINT.md']:
            path=self.dir/f
            if path.exists():
                s=path.read_text(encoding='utf-8')
                pieces.append(f'\n--- {f} ---\n'+(s if f in ('OBJECTIVES.md','AGENTS.md') else s[-12000:]))
        return '\n'.join(pieces)+f'\n\nRemaining seconds: {int(self.remaining())}\nNext task: '+json.dumps(task)+'''\nInspect and implement the highest priority task, discover materially relevant defects, run focused tests. Respect repository AGENTS.md. Do not change trusted verification gates, project scope, or protected user work. Do not push or destroy history. Leave changes in the worktree. Write .autonomous/inbox.json as a regular JSON file with findings, decisions, research (source URLs), errors, discoveries (id,title,priority,checks,depends_on), blocked (id,reason,evidence), and done (boolean). Do not put secrets into any records. The controller alone decides completion. Do not wait or manufacture work.\n'''

    def finish(self,status):
        self.state['status']=status
        self.state['active']=None
        self.save()
        self.log('finished',status=status,sessions=self.state['sessions'])
        print(f'{status}: {self.state["sessions"]} sessions; checkpoint {self.dir / "CHECKPOINT.md"}',flush=True)
        return 0 if status=='verified' else 2

    def run(self,resume=False):
        try:
            self.acquire()
            self.init_or_load()
            if resume and self.stop_file.exists(): self.stop_file.unlink()
            if self.state['status']=='verified':return self.finish('verified')
            if self.budget_reason():return self.finish(self.budget_reason())
            self.state['status']='running';self.save()
            # Initial independent baseline validation; never use a claim to skip.
            if self.verify():return self.finish('verified')
            if not shutil.which(self.config['agent']['argv'][0]):
                append(self.dir/'ERRORS.md',f'\n- {now()} real agent executable not installed: {self.config["agent"]["argv"][0]}.')
                return self.finish('blocked')
            auth = self.config['agent'].get('auth_check_argv')
            if auth:
                result = self.process('preflight','agent-auth',auth,30)
                if result['reason'] != 'exit' or result['exit_code'] != 0:
                    append(self.dir/'ERRORS.md',f'\n- {now()} configured agent authorization check failed; no agent session launched.')
                    return self.finish(self.budget_reason() or 'blocked')
            while not self.budget_reason():
                if self.state['sessions']>=self.config['max_sessions']:return self.finish('budget_exhausted')
                if not self.scope():return self.finish('blocked')
                if self.state['no_progress']>=self.config['max_no_progress']:return self.finish('blocked')
                task=self.choose()
                if not task:return self.finish('blocked')
                before=snapshot(self.project)
                previous_passes=sum(v['passed'] for v in self.state['checks'].values())
                task['attempts']+=1;self.state['sessions']+=1;self.save()
                # Clear stale report only within this dedicated project path.
                inbox=self.project/'.autonomous'/'inbox.json'
                if inbox.parent.is_symlink() or inbox.is_symlink():return self.finish('blocked')
                inbox.parent.mkdir(exist_ok=True)
                if inbox.exists():inbox.unlink()
                result=self.process('agent',task['id'],self.config['agent']['argv'],self.config['session_seconds'],self.prompt(task))
                self.ingest();self.save()
                categories = {d['category'] for d in result.get('diagnostics', []) if d.get('origin') in {'agent_event','stderr'}}
                if 'authentication_failed' in categories:
                    append(self.dir/'ERRORS.md',f'\n- {now()} agent authentication failure; restore authorized authentication before resuming.')
                    return self.finish(self.budget_reason() or 'blocked')
                if self.budget_reason():break
                if self.verify():return self.finish('verified')
                after=snapshot(self.project)
                passes=sum(v['passed'] for v in self.state['checks'].values())
                if before!=after or passes>previous_passes:self.state['no_progress']=0
                else:self.state['no_progress']+=1
                failure=digest([task['id'],result['reason'],result['exit_code'],result.get('error_fingerprints',[])])
                counts=self.state['failure_counts'];counts[failure]=counts.get(failure,0)+1
                if task['status']!='verified' and (task['attempts']>=self.config['max_retries'] or counts[failure]>=self.config['max_retries']):
                    task['status']='blocked';task['blocker']='retry_limit'
                self.save()
                # Bounded backoff, interruptible; fresh process and updated prompt each cycle.
                delay = min(8,2**min(self.state['no_progress'],3))
                if 'rate_limited' in categories: delay = max(delay, min(120, 15 * (2 ** min(task['attempts']-1,3))))
                until=time.monotonic()+min(delay,self.remaining())
                while time.monotonic()<until and not self.budget_reason():time.sleep(.1)
            return self.finish(self.budget_reason() or 'blocked')
        finally:
            for fd in (getattr(self,'repo_fd',None),self.lock_fd):
                if fd is not None:os.close(fd)


def main():
    global STOP
    if len(sys.argv)>2 and sys.argv[1]=='_worker':
        worker(sys.argv[2]);return 0
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--control',type=pathlib.Path,default=ROOT)
    parser.add_argument('--project',type=pathlib.Path)
    parser.add_argument('command',choices=['run','resume','stop','status','doctor','fingerprint','approve-review'])
    parser.add_argument('--gate')
    parser.add_argument('--evidence')
    parser.add_argument('--approve',action='store_true')
    a=parser.parse_args()
    control=a.control.resolve()
    if a.command=='stop':atomic(control/'STOP','stop requested\n');return 0
    if a.command=='status':print(json.dumps(load(control/'STATE.json'),indent=2));return 0
    if a.project is None:parser.error('--project is required')
    if a.command=='doctor':
        cfg=load(control/'CONFIG.json')
        cmds=[cfg['agent']['argv'][0]]+list(dict.fromkeys(v for g in cfg['checks'] for v in ([g['argv'][0]] if 'argv' in g else [])+g.get('requires_executables',[])))
        print(json.dumps({'platform':sys.platform,'python':sys.version.split()[0],'project_exists':a.project.is_dir(),'executables':{c:shutil.which(c) for c in cmds},'agent_auth':'not probed; run real-agent smoke test'},indent=2))
        return 0 if a.project.is_dir() and all(shutil.which(c) for c in cmds) else 2
    if a.command=='fingerprint':
        print(json.dumps(snapshot(a.project.resolve()),indent=2));return 0
    if a.command=='approve-review':
        if not a.approve or not a.evidence or not safe_id(a.gate):parser.error('Explicit --approve, --gate and --evidence required')
        cfg=load(control/'CONFIG.json')
        if not any(g['id']==a.gate and g.get('kind')=='review' for g in cfg['checks']):parser.error('Unknown review gate')
        ctl=Controller(control,a.project)
        try:
            ctl.acquire()
            current=snapshot(a.project.resolve())
            atomic(control/f'review-{a.gate}.json',{'approved':True,'fingerprint':current['fingerprint'],'evidence':bounded_text(a.evidence),'at':now()})
        finally:
            for fd in (getattr(ctl,'repo_fd',None),ctl.lock_fd):
                if fd is not None:os.close(fd)
        print('Review recorded for current source fingerprint.');return 0
    def stop_signal(*_):
        global STOP
        STOP=True
    signal.signal(signal.SIGTERM,stop_signal);signal.signal(signal.SIGINT,stop_signal)
    try:return Controller(control,a.project).run(resume=a.command=='resume')
    except (ValueError,TypeError,KeyError,OSError,RuntimeError,subprocess.SubprocessError) as exc:
        print(f'Controller stopped safely: {type(exc).__name__}: {bounded_text(exc)}',file=sys.stderr)
        return 3


if __name__=='__main__':sys.exit(main())
