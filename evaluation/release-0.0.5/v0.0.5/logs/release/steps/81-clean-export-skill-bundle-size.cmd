$ cd '<scratch>/cleanpkg' && python3 -I -c "
import os
files=0; size=0
for r,d,n in os.walk('skill'):
    for f in n:
        p=os.path.join(r,f)
        assert not os.path.islink(p)
        files+=1; size+=os.path.getsize(p)
print('files',files,'bytes',size,'limit 1048576'); assert size<1048576"
