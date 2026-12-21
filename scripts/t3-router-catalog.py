#!/usr/bin/env python3
"""Refresh the T3 Code router catalog from upstream plus local extra entries."""

import json
import os
import sys
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

UPSTREAM = 'https://raw.githubusercontent.com/router-for-me/models/refs/heads/main/models.json'
REQUIRED_SECTIONS = ('claude', 'codex-free', 'codex-team', 'codex-plus', 'codex-pro',
                     'kimi', 'antigravity', 'xai', 'meta')


def merge(upstream, extra):
    merged = json.loads(json.dumps(upstream))
    added = []
    for section, entries in extra.items():
        target = merged.setdefault(section, [])
        if not isinstance(target, list):
            raise ValueError(f'upstream section {section!r} is not a list')
        ids = {model.get('id') for model in target if isinstance(model, dict)}
        for model in entries:
            model_id = model.get('id')
            if not model_id:
                raise ValueError(f'extra entry in {section!r} has no id')
            if model_id in ids:
                continue
            target.append(model)
            ids.add(model_id)
            added.append(f'{section}:{model_id}')
    return merged, added


def load_json(url_or_path):
    if url_or_path.startswith(('http://', 'https://')):
        with urllib.request.urlopen(url_or_path, timeout=30) as response:
            return json.load(response)
    with open(url_or_path, encoding='utf-8') as source:
        return json.load(source)


def write_atomic(path, data):
    text = json.dumps(data, indent=2) + '\n'
    if path.exists() and path.read_text(encoding='utf-8') == text:
        return False
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + '.')
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as out:
            out.write(text)
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)
    return True


def main():
    if len(sys.argv) != 3:
        sys.exit('Usage: t3-router-catalog.py EXTRA_JSON OUTPUT_PATH')
    extra_path, output_path = Path(sys.argv[1]), Path(sys.argv[2])
    try:
        upstream = load_json(UPSTREAM)
        if not isinstance(upstream, dict) or any(not isinstance(upstream.get(s), list)
                                                  for s in REQUIRED_SECTIONS):
            raise ValueError('upstream catalog is missing required sections')
        extra = load_json(str(extra_path))
        if not isinstance(extra, dict):
            raise ValueError('extra catalog must be a JSON object')
        merged, added = merge(upstream, extra)
        changed = write_atomic(output_path, merged)
    except (OSError, ValueError, TypeError, KeyError, urllib.error.URLError) as error:
        # Keep the last valid catalog; the service starts with the embedded one if none exists.
        print(f'Catalog refresh failed ({type(error).__name__}); keeping existing catalog.',
              file=sys.stderr)
        return
    suffix = f'; added {", ".join(added)}' if added else ''
    print(f'{"Updated" if changed else "Unchanged"} {output_path} '
          f'({len(merged["claude"])} Claude models{suffix}).')


if __name__ == '__main__':
    main()
