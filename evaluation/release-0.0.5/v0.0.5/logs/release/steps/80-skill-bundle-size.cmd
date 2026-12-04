$ (cd <repo>) python3 -I -c 
import os
files = 0; size = 0
for root, dirs, names in os.walk('skill'):
    for n in names:
        p = os.path.join(root, n)
        if os.path.islink(p): raise SystemExit('symlink ' + p)
        files += 1; size += os.path.getsize(p)
print('files', files, 'bytes', size, 'limit 1048576')
assert size < 1048576
