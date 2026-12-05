#!/usr/bin/env python3
"""Merge the bundled EQResource watch list into a user's SpawnMaster INI."""
import argparse
import configparser
from datetime import datetime, timezone
import os
from pathlib import Path
import re
import stat
import tempfile

CATALOG = Path(__file__).with_name('MQ2SpawnMaster.ini')
HEADER = re.compile(r'^[\ufeff \t]*\[([^]\r\n]+)\][^\r\n]*\r?$', re.MULTILINE)
SLOT = re.compile(r'^(?:spawn|sound)(\d+)$', re.IGNORECASE)


def parse(text):
    ini = configparser.ConfigParser(interpolation=None, delimiters=('=',), strict=True)
    ini.read_string(text.removeprefix('\ufeff'))
    if len({s.casefold() for s in ini.sections()}) != len(ini.sections()):
        raise ValueError('Duplicate section names differing only by case')
    return ini


def canonical(value):
    return value.strip().strip('"').removeprefix('#')


def merge(source, current):
    """Add missing patterns only; preserve settings, sounds, comments and keys."""
    catalog, existing = parse(source), parse(current)
    sections = {s.casefold(): s for s in existing.sections()}
    headers = list(HEADER.finditer(current))
    spans = {m[1].casefold(): (m.end(), headers[i+1].start() if i+1<len(headers) else len(current))
             for i, m in enumerate(headers)}
    newline = '\r\n' if '\r\n' in current else '\n'
    inserts, new_sections, added = [], [], 0
    for section in catalog.sections():
        wanted = [v for k,v in catalog.items(section) if re.fullmatch(r'spawn\d+', k)]
        if not wanted:
            continue
        actual = sections.get(section.casefold())
        values = dict(existing.items(actual)) if actual else {}
        known = {canonical(v) for k,v in values.items() if re.fullmatch(r'spawn\d+', k)}
        missing = []
        for value in wanted:
            key = canonical(value)
            if key not in known:
                missing.append(value); known.add(key)
        if not missing:
            continue
        # Avoid attaching an orphaned custom SoundN to a new SpawnN.
        used = [int(m[1]) for k in values if (m := SLOT.fullmatch(k))]
        first = max(used, default=-1)+1
        rows = ''.join(f'Spawn{first+i}={name}{newline}' for i,name in enumerate(missing))
        added += len(missing)
        if actual:
            start,end = spans[section.casefold()]
            body = current[start:end]
            tail = re.search(r'(?:^[ \t]*(?:[;#][^\r\n]*)?\r?\n)*\Z', body, re.MULTILINE)
            at = start + (tail.start() if tail else len(body))
            prefix = newline if at and current[at-1]!='\n' else ''
            inserts.append((at,prefix+rows))
        else:
            new_sections.append(f'[{section}]{newline}'+rows)
    for at, text in sorted(inserts, reverse=True):
        current = current[:at]+text+current[at:]
    if new_sections:
        current = current.rstrip('\r\n')+newline+newline+(newline.join(new_sections))
    return current, added, len(new_sections)


def update(source, target, dry_run=False):
    target = target.expanduser().resolve()
    original = target.read_bytes() if target.exists() else None
    text = source.read_text(encoding='utf-8')
    if original is None:
        catalog = parse(text)
        counts = [sum(bool(re.fullmatch(r'spawn\d+',k)) for k in catalog[s]) for s in catalog.sections()]
        updated, added, zones = text, sum(counts), sum(n>0 for n in counts)
    else:
        updated,added,zones = merge(text,original.decode('utf-8'))
    if not added or dry_run:
        return added,zones,None
    target.parent.mkdir(parents=True,exist_ok=True)
    backup = None
    if original is not None:
        if target.read_bytes()!=original:
            raise RuntimeError('INI changed during import; retry after the edit completes')
        stamp = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S-%f')
        backup = target.with_name(target.name+'.'+stamp+'.bak')
        with backup.open('xb') as handle:
            handle.write(original)
    mode = stat.S_IMODE(target.stat().st_mode) if original is not None else 0o644
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=target.parent,delete=False) as handle:
            temporary = Path(handle.name)
            os.fchmod(handle.fileno(),mode)
            handle.write(updated.encode('utf-8')); handle.flush(); os.fsync(handle.fileno())
        os.replace(temporary,target)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
    return added,zones,backup


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,default=CATALOG)
    parser.add_argument('--target',type=Path,required=True)
    parser.add_argument('--dry-run',action='store_true')
    args = parser.parse_args()
    added,zones,backup = update(args.source,args.target,args.dry_run)
    print(f'{"Would add" if args.dry_run else "Added"} {added} patterns across {zones} new zones')
    if backup:
        print(f'Backup: {backup}')
