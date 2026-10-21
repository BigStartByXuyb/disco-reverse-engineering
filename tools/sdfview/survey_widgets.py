# -*- coding: utf-8 -*-
"""摸底 `^Xnn,...` 控件行：有哪几种前缀、每种几个字段、字段都长什么样。"""
import collections
import glob
import os
import re
import sys

sys.stdout.reconfigure(encoding='utf-8')

ROOT = r'D:\DISCO\6000\cver\360\sdf'

files = sorted(glob.glob(os.path.join(ROOT, '*.sdf'))
               + glob.glob(os.path.join(ROOT, '*.sds'))
               + glob.glob(os.path.join(ROOT, '*.sdm')))

# 控件行形如  ^T01,^F01,170, 13,163, 25,...   （第一个 token 是 ^ 开头的 ID）
WIDGET = re.compile(r'^\s*(\^[A-Za-z0-9_]+)\s*,(.*)$')

prefix_count = collections.Counter()
prefix_arity = collections.defaultdict(collections.Counter)
prefix_samples = collections.defaultdict(list)
first_tok_count = collections.Counter()   # 第一个 token 的字母部分

for p in files:
    b = open(p, 'rb').read()
    t = b.decode('cp932', 'replace')
    for line in t.splitlines():
        m = WIDGET.match(line)
        if not m:
            continue
        wid, rest = m.group(1), m.group(2)
        # 前缀 = ^ 后第一个字母
        letter = re.match(r'\^([A-Za-z]*)', wid).group(1) or '?'
        prefix_count[letter] += 1
        # 切字段（处理引号）
        fields, cur, inq = [], '', False
        for ch in rest:
            if ch == '"':
                inq = not inq
                cur += ch
            elif ch == ',' and not inq:
                fields.append(cur.strip())
                cur = ''
            else:
                cur += ch
        fields.append(cur.strip())
        prefix_arity[letter][len(fields)] += 1
        first_tok_count[wid + '|' + (fields[0] if fields else '')] += 1
        if len(prefix_samples[letter]) < 4:
            prefix_samples[letter].append(os.path.basename(p) + ' | ' + line.strip()[:120])

print('文件 %d' % len(files))
print()
print('=== 控件前缀（^ 后第一个字母）分布 ===')
for k, v in prefix_count.most_common():
    ar = ', '.join('%d字段×%d' % (a, c) for a, c in prefix_arity[k].most_common(4))
    print('  ^%-3s  %7d 次   字段数: %s' % (k, v, ar))
print()
print('=== 每前缀样例 ===')
for k, _ in prefix_count.most_common():
    print('--- ^%s' % k)
    for s in prefix_samples[k]:
        print('    ', s)
