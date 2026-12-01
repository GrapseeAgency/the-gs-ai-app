#!/usr/bin/env python3
"""Independent native source/evidence coverage gate. Not a visual quality oracle."""
import hashlib
import json
import re
from pathlib import Path, PurePosixPath
import sys

REQUIRED = {'navigation', 'chat', 'composer', 'attachments', 'settings', 'library', 'voice', 'onboarding', 'billing', 'overlays'}


def file_digest(path):
    h=hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda:stream.read(1024*1024),b''):
            h.update(chunk)
    return h.hexdigest()


def verify(root):
    root=root.resolve()
    path=root/'.autonomous/evidence.json'
    if path.is_symlink() or path.parent.is_symlink() or not path.is_file():
        raise ValueError('Missing regular evidence file')
    if path.stat().st_size > 2*1024*1024:
        raise ValueError('Evidence exceeds 2 MiB limit')
    evidence=json.loads(path.read_text(encoding='utf-8'))
    if not isinstance(evidence,dict): raise ValueError('Evidence must be an object')
    cache={}
    for platform in ('android','ios'):
        entries=evidence.get(platform)
        if not isinstance(entries,list) or len(entries)>1000: raise ValueError(platform+' must be a bounded list')
        covered=set()
        for e in entries:
            if not isinstance(e,dict): raise ValueError('Invalid evidence entry')
            area=e.get('area')
            if area not in REQUIRED: raise ValueError(platform+' unknown area')
            label=platform+'/'+area
            if not all(isinstance(e.get(k),str) and e[k].strip() and len(e[k])<=20000 for k in ('source','finding','verification','limitations')):
                raise ValueError(label+' requires source, finding, verification and limitations')
            relative=PurePosixPath(e['source'])
            if relative.is_absolute() or not relative.parts or relative.parts[0]!=platform or '..' in relative.parts or '\\' in e['source']:
                raise ValueError(label+' source must be a relative file in the declared platform')
            source=root.joinpath(*relative.parts)
            if not source.is_file() or source.is_symlink() or not source.resolve().is_relative_to((root/platform).resolve()) or not source.resolve().is_relative_to(root):
                raise ValueError(label+' source is missing or outside the project')
            expected=e.get('source_sha256')
            if not isinstance(expected,str) or not re.fullmatch(r'[0-9a-f]{64}',expected):
                raise ValueError(label+' requires a valid source_sha256')
            if source not in cache:cache[source]=file_digest(source)
            if expected!=cache[source]:raise ValueError(label+' source changed since evidence was recorded')
            covered.add(area)
        if covered != REQUIRED:raise ValueError(platform+' missing coverage: '+', '.join(sorted(REQUIRED-covered)))
    return len(cache)


def main():
    try:
        count=verify(Path.cwd())
    except (OSError,ValueError,TypeError,KeyError) as exc:
        # Avoid logging untrusted JSON content or operating-system filenames.
        print('Audit coverage incomplete: '+(str(exc) if type(exc) is ValueError else type(exc).__name__),file=sys.stderr)
        return 1
    print(f'Audit coverage bound to {count} current source files; independent review still required.')
    return 0


if __name__=='__main__':sys.exit(main())
