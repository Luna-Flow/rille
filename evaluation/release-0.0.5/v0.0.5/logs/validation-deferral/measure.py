"""Eager vs deferred full validation, measured on real workloads.

usage: python3 measure.py <rille.exe> <scratch dir> <name>=<module>:<package>[:<target>] ...

For each workload and scenario, runs the P01 command sequence twice, once
with `validate` right after every scan (eager) and once with one `validate`
of the cited dataset just before the report (deferred), three times each,
alternating. Records the command count, stdout bytes, artifact bytes, elapsed
wall time per run, and the identity (dataset id and a SHA-256 over every file)
of the dataset the report cites. Prints one JSON document.

Scenario A: one dataset, scanned, queried, reported.
Scenario B: an exploratory package scan used to choose one declaration, then
a scan of that declaration alone, which is the only dataset the report cites.
"""
import hashlib, json, os, shutil, subprocess, sys, time

exe, scratch = sys.argv[1], sys.argv[2]
workloads = []
for arg in sys.argv[3:]:
    name, rest = arg.split('=', 1)
    parts = rest.split(':')
    workloads.append((name, parts[0], parts[1], parts[2] if len(parts) > 2 else 'native'))

def tree_digest(d):
    h = hashlib.sha256()
    for root, _, files in sorted(os.walk(d)):
        for f in sorted(files):
            p = os.path.join(root, f)
            h.update(os.path.relpath(p, d).encode() + b'\0' + hashlib.sha256(open(p, 'rb').read()).digest())
    return h.hexdigest()

def tree_bytes(d):
    return sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(d) for f in fs)

class Run:
    def __init__(self):
        self.commands = 0; self.stdout = 0; self.validates = 0; self.log = []
    def rille(self, *args, ok=(0,)):
        t = time.perf_counter()
        p = subprocess.run([exe, *args], capture_output=True)
        dt = time.perf_counter() - t
        self.commands += 1; self.stdout += len(p.stdout)
        if args[0] == 'validate': self.validates += 1
        self.log.append({'args': [a if not a.startswith(scratch) else '<scratch>' + a[len(scratch):] for a in args],
                         'status': p.returncode, 'stdout_bytes': len(p.stdout), 'elapsed_s': round(dt, 4)})
        if p.returncode not in ok:
            raise SystemExit(f'{args}: exit {p.returncode}: {p.stdout[:300]!r} {p.stderr[:300]!r}')
        return p.stdout

def queries(run, db):
    run.rille('coverage', '--db', db, '--limit', '10', '--max-output-bytes', '12000')
    run.rille('findings', '--db', db, '--group-by', 'rule', '--max-output-bytes', '12000')
    page = json.loads(run.rille('findings', '--db', db, '--format', 'compact', '--limit', '10', '--max-output-bytes', '12000'))
    items = page.get('candidates') or page.get('items') or []
    if items:
        cid = items[0]['id']
        # A budget refusal (exit 2) is part of the procedure: P01 records it
        # and moves on, so it is counted, not treated as a failure.
        run.rille('inspect', '--db', db, '--id', cid, '--view', 'summary', '--max-output-bytes', '12000', ok=(0, 2))
        run.rille('inspect', '--db', db, '--id', cid, '--view', 'evidence', '--max-output-bytes', '48000', ok=(0, 2))
    return items

def fresh(path):
    shutil.rmtree(path, ignore_errors=True); os.makedirs(path)
    return path

def scenario(name, module, package, target, mode, which):
    # Both modes use directory names of one length, so the paths echoed in
    # stdout do not make the byte counts differ.
    run = Run(); base = os.path.join(scratch, f'{name}-{which}-' + {'eager': 'EAGER', 'deferred': 'DEFER'}[mode])
    t0 = time.perf_counter()
    db = fresh(base + '-db')
    run.rille('scan', '--module', module, '--package', package, '--target', target, '--profile', 'evidence',
              '--findings', 'selected', '--out', db, '--format', 'summary')
    if mode == 'eager': run.rille('validate', '--db', db)
    items = queries(run, db)
    cited = db
    if which == 'B':
        # Choose the declaration of the first candidate and rescan it alone.
        inv = json.loads(run.rille('inventory', '--module', module, '--target', target))
        if not items:
            raise SystemExit('no candidate to narrow to')
        site = items[0]['first_site']
        display = site['site'].split('::', 1)[1].split('#', 1)[0]
        line = site['start'][0]
        # The declaration that contains the first site: same file and display
        # name, the last one starting at or before the site.
        matches = [d for d in inv['declarations']
                   if d['id']['file'] == site['file'] and d['display'] == display and d['id']['start'][0] <= line]
        if not matches:
            raise SystemExit(f'no declaration for {site}')
        selector = max(matches, key=lambda d: d['id']['start'])['selector']
        cited = fresh(base + '-db2')
        run.rille('scan', '--module', module, '--package', package, '--target', target, '--profile', 'evidence',
                  '--findings', 'selected', '--declaration-id', selector, '--out', cited, '--format', 'summary')
        if mode == 'eager': run.rille('validate', '--db', cited)
        queries(run, cited)
    if mode == 'deferred': run.rille('validate', '--db', cited)
    elapsed = time.perf_counter() - t0
    manifest = json.load(open(os.path.join(cited, 'manifest.json')))
    artifact = sum(tree_bytes(d) for d in {db, cited})
    return {'commands': run.commands, 'validates': run.validates, 'stdout_bytes': run.stdout,
            'artifact_bytes': artifact, 'elapsed_s': round(elapsed, 3),
            'cited_dataset': manifest.get('dataset_id') or manifest.get('dataset'),
            'cited_tree_sha256': tree_digest(cited), 'log': run.log}

out = {'schema': 'rille.validation-deferral/1', 'workloads': []}
for name, module, package, target in workloads:
    w = {'name': name, 'package': package, 'target': target, 'scenarios': {}}
    for which in ('A', 'B'):
        samples = {'eager': [], 'deferred': []}
        for rep in range(3):
            for mode in (('eager', 'deferred') if rep % 2 == 0 else ('deferred', 'eager')):
                samples[mode].append(scenario(name, module, package, target, mode, which))
        summary = {}
        for mode, runs in samples.items():
            first = runs[0]
            assert all(r['commands'] == first['commands'] and r['stdout_bytes'] == first['stdout_bytes'] for r in runs)
            ts = sorted(r['elapsed_s'] for r in runs)
            summary[mode] = {k: first[k] for k in ('commands', 'validates', 'stdout_bytes', 'artifact_bytes', 'cited_dataset', 'cited_tree_sha256')}
            summary[mode]['elapsed_s'] = ts; summary[mode]['elapsed_median_s'] = ts[1]
            summary[mode]['validate_elapsed_s'] = [c['elapsed_s'] for r in runs for c in r['log'] if c['args'][0] == 'validate']
            summary[mode]['commands_run'] = first['log']
        summary['same_cited_dataset'] = summary['eager']['cited_tree_sha256'] == summary['deferred']['cited_tree_sha256']
        w['scenarios'][which] = summary
    out['workloads'].append(w)
print(json.dumps(out, indent=1))
