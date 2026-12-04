import json, sys, collections
F = sys.argv[1] + '/f03'
def load(db):
    c = {}
    for l in open(db + '/candidates.jsonl'):
        x = json.loads(l); c[x['id']] = x
    return c
b = load(F + '/before-db'); a = load(F + '/after-db')
rows = json.load(open(F + '/recovery-entries.json'))
recovered = {r['declaration_identity'].rsplit(' kind=', 1)[0] for r in rows if r['new_status'] == 'complete'}
dropped = {d['declaration'].rsplit(' kind=', 1)[0] for d in json.load(open(F + '/dropped-entries.json'))}
def owners(x): return {s.get('declaration') for s in x['sites']}
only_b = [x for k, x in b.items() if k not in a]; only_a = [x for k, x in a.items() if k not in b]
def classify(x, mine, other):
    o = owners(x)
    if o & mine: return 'owned_by_' + other
    return 'other'
res = {
  'before_total': len(b), 'after_total': len(a), 'common': len(set(a) & set(b)),
  'only_before': collections.Counter(' '.join((x['rule'], classify(x, dropped, 'dropped_target_excluded'))) for x in only_b),
  'only_after': collections.Counter(' '.join((x['rule'], classify(x, recovered, 'recovered'))) for x in only_a),
}
# unexplained differences
res['only_before_other'] = [(x['rule'], sorted(owners(x))) for x in only_b if not owners(x) & dropped]
res['only_after_other'] = [(x['rule'], sorted(owners(x))) for x in only_a if not owners(x) & recovered]
sb = json.load(open(F + '/before-scan.json'))['statistics']; sa = json.load(open(F + '/after-scan.json'))['statistics']
res['evidence'] = {k: [sb[k], sa[k]] for k in sb if k.startswith('evidence_') or k.startswith('candidates_')}
out = json.loads(json.dumps(res))
json.dump(out, open(F + '/distribution.json', 'w'), indent=1)
print(json.dumps(out, indent=1))
