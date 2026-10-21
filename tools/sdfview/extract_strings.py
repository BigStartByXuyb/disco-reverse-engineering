# -*- coding: utf-8 -*-
"""从 PE 里抽字符串，筛出「变量名 / 命令词」样式的候选。"""
import re
import sys

sys.stdout.reconfigure(encoding='utf-8')

VAR_PAT = re.compile(r'^[A-Z][A-Z0-9_]{3,}$')
DOLLAR_PAT = re.compile(r'^[A-Za-z0-9_.]*\$[A-Za-z0-9_$]+$')


def strings(path, minlen=3):
    b = open(path, 'rb').read()
    raw = re.findall(rb'[\x20-\x7e]{%d,}' % minlen, b)
    seen = set()
    out = []
    for x in raw:
        t = x.decode('ascii')
        if t not in seen:
            seen.add(t)
            out.append(t)
    return out


def main():
    path = sys.argv[1]
    ss = strings(path)
    print('unique strings:', len(ss))
    cand = [t for t in ss if VAR_PAT.match(t) or DOLLAR_PAT.match(t)]
    print('=== 候选变量名 / 命令 (%d) ===' % len(cand))
    for t in cand:
        print('  ', t)


if __name__ == '__main__':
    main()
