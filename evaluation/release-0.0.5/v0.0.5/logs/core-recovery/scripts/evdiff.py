import json, glob, collections, sys
F = sys.argv[1] + '/f03'
def ev(db):
    out = collections.defaultdict(dict)
    for f in glob.glob(db + '/evidence/*.jsonl'):
        for l in open(f):
            x = json.loads(l); x.pop('dataset', None)
            out[x['candidate']][(x['proposition'], json.dumps(x.get('subject'), sort_keys=True))] = x
    return out
def cands(db): return {json.loads(l)['id']: json.loads(l) for l in open(db + '/candidates.jsonl')}
def decl(d):
    disp = (d['owner'] + '::' + d['name']) if d['owner'] else d['name']
    return f"{d['package']}:{d['file']}:{d['start'][0]}:{d['start'][1]} {disp} kind={d['kind']}"
b = ev(F + '/before-db'); a = ev(F + '/after-db'); cb = cands(F + '/before-db'); ca = cands(F + '/after-db')
rows = json.load(open(F + '/recovery-entries.json'))
rec = {r['declaration_identity'] for r in rows if r['new_status'] == 'complete'}
dropped = {d['declaration'] for d in json.load(open(F + '/dropped-entries.json'))}
report = {'common_candidates_with_evidence': len(set(a) & set(b)), 'identical': 0, 'differing': []}
for k in sorted(set(a) & set(b)):
    if a[k] == b[k]:
        report['identical'] += 1; continue
    changed = [rk[0] for rk in a[k] if rk in b[k] and (a[k][rk]['judgment']['judgment'] != b[k][rk]['judgment']['judgment'] or a[k][rk].get('necessary') != b[k][rk].get('necessary'))]
    keyset_same = set(a[k]) == set(b[k])
    ob = collections.Counter(decl(o['entry']['declaration']) for o in cb[k]['occurrences'])
    oa = collections.Counter(decl(o['entry']['declaration']) for o in ca[k]['occurrences'])
    extra = oa - ob; missing = ob - oa
    report['differing'].append({
        'candidate': k, 'rule': ca[k]['rule'], 'records_same_propositions_and_subjects': keyset_same,
        'judgment_or_necessity_changes': changed,
        'occurrences_before': sum(ob.values()), 'occurrences_after': sum(oa.values()),
        'occurrences_lost': sum(missing.values()),
        'lost_occurrences_from': sorted(missing), 'lost_all_from_dropped_target_excluded_entries': set(missing) <= dropped,
        'extra_occurrences_from': sorted(extra), 'extra_all_from_recovered_entries': set(extra) <= rec,
    })
json.dump(report, open(F + '/evidence-diff.json', 'w'), indent=1)
print(json.dumps(report, indent=1))
