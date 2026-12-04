import json, os, re, subprocess, sys, hashlib, collections
S = sys.argv[1]; F = S + '/f03'; CORE = S + '/core889'; EXE = F + '/rille-after.exe'

def ents(db):
    out = {}
    for l in open(db + '/entries.jsonl'):
        e = json.loads(l); d = e['entry']['declaration']
        out[(d['file'], d['kind'], d['owner'], d['name'], tuple(d['start']))] = e
    return out

def key_of(text):
    # "builtin:builtin/show.mbt:145:1 StringView::escape_to kind=method"
    m = re.match(r'([^:]*):(.+):(\d+):(\d+) (\S+) kind=(\w+)$', text)
    pkg, file, line, col, disp, kind = m.groups()
    owner, name = (disp.split('::', 1) if '::' in disp else ('', disp))
    return (file, kind, owner, name, (int(line), int(col)))

def cands(db):
    # candidate count per owning declaration text
    c = collections.Counter()
    rules = collections.Counter()
    for l in open(db + '/candidates.jsonl'):
        x = json.loads(l); rules[x['rule']] += 1
        for d in {s.get('declaration') for s in x['sites']}:
            c[d] += 1
    return c, rules

def root_matches(db, entry):
    g = entry.get('graph')
    if not g: return None
    graph = json.load(open(db + '/' + g))
    nodes = graph['nodes'] if 'nodes' in graph else graph['graph']['nodes']
    root = nodes[0]
    span = root['span']
    start = entry['entry']['declaration']['start']
    return [span['start_line'] if 'start_line' in span else span['start'][0],
            span['start_col'] if 'start_col' in span else span['start'][1]] == start

before = ents(F + '/before-db'); after = ents(F + '/after-db')
failed = json.load(open(F + '/before-failed.json'))
diags = [json.loads(l) for l in open(F + '/after-db/diagnostics.jsonl')]
excluded_msgs = {d['message'] for d in diags if d['kind'] == 'target_excluded_declaration'}
cand_after, rules_after = cands(F + '/after-db')
cand_before, rules_before = cands(F + '/before-db')

def excluded_reason(declaration_text):
    ref = declaration_text.rsplit(' kind=', 1)[0]
    for m in excluded_msgs:
        if m.startswith('declaration ' + ref + ' is not built'):
            return m
    return None

rows = []
for f in failed:
    k = key_of(f['declaration'])
    row = {
        'declaration_identity': f['declaration'],
        'selector': f['selector'],
        'old_status': f['status'],
        'old_reason': '; '.join(f['reasons']),
    }
    e = after.get(k)
    if e is None:
        row.update(new_status='not_an_entry', new_reason=excluded_reason(f['declaration']) or 'MISSING',
                   root_matches=None, finding_count=0, resolution_stage=None, semantic_stage=None)
    else:
        ref = f['declaration'].rsplit(' kind=', 1)[0]
        row.update(new_status=e['status'], new_reason='; '.join(e['reasons']),
                   root_matches=root_matches(F + '/after-db', e),
                   finding_count=cand_after.get(ref, 0),
                   resolution_stage=e['stages']['resolution']['status'],
                   semantic_stage=e['stages']['semantic']['status'])
    # Retry with the exact selector.
    out = F + '/retry/' + hashlib.sha256(f['selector'].encode()).hexdigest()[:16]
    subprocess.run(['rm', '-rf', out]); os.makedirs(out)
    p = subprocess.run([EXE, 'scan', '--module', CORE, '--package', 'builtin', '--target', 'native',
                        '--profile', 'evidence', '--declaration-id', f['selector'], '--out', out,
                        '--format', 'summary'], capture_output=True, text=True)
    if p.returncode == 0:
        r = ents(out); (re_,) = r.values() if len(r) == 1 else (None,)
        row['retry'] = {'exit': 0, 'entries': len(r),
                        'status': re_['status'] if re_ else None,
                        'root_matches': root_matches(out, re_) if re_ else None,
                        'same_entry_id': re_ is not None and e is not None and re_['entry']['entry_id'] == e['entry']['entry_id']}
    else:
        row['retry'] = {'exit': p.returncode, 'stderr': p.stderr.strip()[:300]}
    subprocess.run(['rm', '-rf', out])
    rows.append(row)

gone = []
for k, e in before.items():
    if k not in after:
        d = e['entry']['declaration']
        text = f"{d['package']}:{d['file']}:{d['start'][0]}:{d['start'][1]} " + (f"{d['owner']}::{d['name']}" if d['owner'] else d['name'])
        gone.append({'declaration': text + ' kind=' + d['kind'], 'old_status': e['status'],
                     'old_reason': '; '.join(e['reasons']), 'excluded_by': excluded_reason(text + ' kind=x')})
builtin_excluded = sorted(m for m in excluded_msgs if m.startswith('declaration builtin:'))

summary = {
    'workload': {'module': 'moonbitlang/core 889712cf (tree 7ac46564…)', 'package': 'builtin', 'target': 'native', 'profile': 'evidence'},
    'before': json.load(open(F + '/before-scan.json'))['coverage'] | {'dataset': json.load(open(F + '/before-scan.json'))['dataset']},
    'after': json.load(open(F + '/after-scan.json'))['coverage'] | {'dataset': json.load(open(F + '/after-scan.json'))['dataset']},
    'old_failed': len(rows),
    'new_status_counts': collections.Counter(r['new_status'] for r in rows),
    'old_reason_classes': collections.Counter(
        'ambiguous' if 'definitions of' in r['old_reason'] else
        'wrong_graph_declaration' if 'does not belong' in r['old_reason'] else
        'extern_stub' if 'extern stub' in r['old_reason'] else 'other' for r in rows),
    'retry_exit_counts': collections.Counter(r['retry']['exit'] for r in rows),
    'entries_dropped_from_selection': len(gone),
    'dropped_all_target_excluded': all(g['excluded_by'] for g in gone),
    'builtin_target_excluded_declarations': len(builtin_excluded),
    'candidates_by_rule': {'before': rules_before, 'after': rules_after},
}
for k in ('new_status_counts', 'old_reason_classes', 'retry_exit_counts'):
    summary[k] = dict(summary[k])
json.dump(rows, open(F + '/recovery-entries.json', 'w'), indent=1)
json.dump(gone, open(F + '/dropped-entries.json', 'w'), indent=1)
json.dump(builtin_excluded, open(F + '/builtin-target-excluded.json', 'w'), indent=1)
json.dump(summary, open(F + '/recovery-summary.json', 'w'), indent=1, default=dict)
print(json.dumps(summary, indent=1, default=dict))
