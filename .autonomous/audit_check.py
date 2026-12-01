#!/usr/bin/env python3
"""GS-AI project-specific evidence schema gate, not a visual quality oracle."""
import json
from pathlib import Path
import sys

REQUIRED = {'navigation', 'chat', 'composer', 'attachments', 'settings', 'library', 'voice', 'onboarding', 'billing', 'overlays'}
try:
    evidence = json.loads(Path('.autonomous/evidence.json').read_text(encoding='utf-8'))
    for platform in ('android', 'ios'):
        entries = evidence[platform]
        if not isinstance(entries,list): raise ValueError(platform+' must be a list')
        covered=set()
        for e in entries:
            if not isinstance(e,dict): raise ValueError('Invalid evidence entry')
            screen=e.get('area')
            if screen not in REQUIRED: raise ValueError('Unknown area')
            if not all(isinstance(e.get(k),str) and e[k].strip() for k in ('source','finding','verification','limitations')):
                raise ValueError('Each area needs source, finding, verification and limitations')
            covered.add(screen)
        if covered != REQUIRED: raise ValueError(platform+' missing coverage: '+', '.join(sorted(REQUIRED-covered)))
except (OSError,ValueError,TypeError,KeyError) as exc:
    print('Audit coverage incomplete: '+str(exc),file=sys.stderr)
    sys.exit(1)
print('Audit schema and screen coverage present; independent review is still required.')
