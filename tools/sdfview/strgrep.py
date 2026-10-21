# -*- coding: utf-8 -*-
"""从二进制/文本里找串。

用法:
    python strgrep.py <文件或目录> <关键词1> [关键词2 ...] [--width N] [--min N]

关键词默认不区分大小写、按子串匹配。目录会递归。
"""
import os
import re
import sys

sys.stdout.reconfigure(encoding='utf-8')


def all_strings(path, minlen):
    b = open(path, 'rb').read()
    pat = rb'[\x20-\x7e]{%d,}' % minlen
    seen = set()
    out = []
    for x in re.findall(pat, b):
        t = x.decode('ascii')
        if t not in seen:
            seen.add(t)
            out.append(t)
    return out


def main():
    args = sys.argv[1:]
    width, minlen = 150, 3
    if '--width' in args:
        i = args.index('--width')
        width = int(args[i + 1])
        del args[i:i + 2]
    if '--min' in args:
        i = args.index('--min')
        minlen = int(args[i + 1])
        del args[i:i + 2]
    if len(args) < 2:
        print(__doc__)
        return
    target, keys = args[0], [k.lower() for k in args[1:]]

    files = []
    if os.path.isdir(target):
        for root, _, fs in os.walk(target):
            for f in fs:
                files.append(os.path.join(root, f))
    else:
        files = [target]

    for p in files:
        try:
            ss = all_strings(p, minlen)
        except Exception:
            continue
        hits = [t for t in ss if any(k in t.lower() for k in keys)]
        if hits:
            print('=' * 20, p)
            for t in hits:
                print('  ', t[:width])


if __name__ == '__main__':
    main()
