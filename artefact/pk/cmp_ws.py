# -*- coding: utf-8 -*-
import sys, json
a = json.load(open('/root/pk/ws_old.json'))
b = json.load(open('/root/pk/ws_new.json'))
f = lambda rs: [(r['nanoId'], r.get('status'), r.get('currentUserName'), r.get('occupantMentorGroupName')) for r in rs]
fa, fb = f(a), f(b)
print('rows', len(fa), len(fb))
diff = [(x, y) for x, y in zip(fa, fb) if x != y]
print('diff rows', len(diff))
for x, y in diff[:5]:
    print('OLD', x)
    print('NEW', y)
print('old occupied', sum(1 for r in a if r.get('currentUserName')), 'new occupied', sum(1 for r in b if r.get('currentUserName')))
