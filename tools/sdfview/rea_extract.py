# -*- coding: utf-8 -*-
"""从 rea 的 analyze_function 落盘结果里只抽出伪代码 / 引用串 / 调用者。

用法:
    python rea_extract.py <落盘文件> [--strings] [--callers]
"""
import json
import sys

sys.stdout.reconfigure(encoding='utf-8')


def main():
    p = sys.argv[1]
    want_strings = '--strings' in sys.argv
    want_callers = '--callers' in sys.argv
    d = json.load(open(p, encoding='utf-8'))
    nr = d['normalized_result']
    proc = nr.get('procedure', {})
    print('=== 过程 %s @ %s ===' % (proc.get('name'), proc.get('address')))
    pc = nr.get('pseudocode', '')
    print('伪代码 %d 字符' % len(pc))
    print(pc)
    if want_strings:
        print('=== 引用的字符串 ===')
        for s in nr.get('referenced_strings') or []:
            if isinstance(s, dict):
                print('   ', s.get('address'), repr(s.get('value')))
            else:
                print('   ', repr(s))
    if want_callers:
        print('=== 调用者 ===')
        for c in nr.get('callers') or []:
            print('   ', c if not isinstance(c, dict) else c.get('name') or c.get('address'))


if __name__ == '__main__':
    main()
