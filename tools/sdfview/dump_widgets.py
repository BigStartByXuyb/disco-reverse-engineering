# -*- coding: utf-8 -*-
"""转储某个屏幕最终解析出的控件清单（调试渲染器用）。

用法:
    python dump_widgets.py MENU10.SDF [--wmin N] [--letter L,T,B]
"""
import os
import re
import sys

sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, r'D:\DISCO\tools\sdfview')
import sdflib as S  # noqa: E402


def main():
    name = sys.argv[1]
    wmin = 0
    letters = None
    for a in sys.argv[2:]:
        if a.startswith('--wmin='):
            wmin = int(a.split('=')[1])
        if a.startswith('--letter='):
            letters = set(a.split('=')[1].split(','))

    store = S.load_dat_store()
    path = os.path.join(S.SDFDIR, name)
    secs = S.parse_screen_file(path)
    ini = {}
    for kind, val in secs.get('INIT', []):
        if kind == 'raw' and '=' in val:
            k, v = val.split('=', 1)
            ini[k.strip().upper()] = v.strip()
    print('INIT:', ini)

    layers = []
    if ini.get('STATUS'):
        layers.append(('STATUS', S.parse_screen_file(os.path.join(S.SDFDIR, ini['STATUS']))))
    if ini.get('MENUKEY'):
        layers.append(('MENUKEY', S.parse_screen_file(os.path.join(S.SDFDIR, ini['MENUKEY']))))
    layers.append(('SCREEN', secs))

    rows = []
    for label, sc in layers:
        for secname, entries in sc.items():
            if not secname.startswith('FIELD'):
                continue
            if secname not in ('FIELD', 'FIELD.COMMON'):
                continue
            for kind, val in S.apply_cond(entries, store):
                if kind != 'w':
                    continue
                f = val['f'] + [''] * 24
                letter = re.match(r'\^([A-Za-z]*)', val['id']).group(1).upper()
                try:
                    x, y, w, h = int(f[1]), int(f[2]), int(f[3]), int(f[4])
                except Exception:
                    continue
                if w < wmin:
                    continue
                if letters and letter not in letters:
                    continue
                rows.append((label, secname, val['id'], x, y, w, h, f[5], f[6], ','.join(f[7:12])))

    rows.sort(key=lambda r: (r[3], r[4]))
    print()
    print('共 %d 条（按 x,y 排序）' % len(rows))
    print('%-8s %-14s %-7s %5s %5s %5s %5s  %-28s %-8s %s' %
          ('层', '段', 'id', 'x', 'y', 'w', 'h', '文本', '字体', '后5字段'))
    for r in rows:
        print('%-8s %-14s %-7s %5d %5d %5d %5d  %-28s %-8s %s' %
              (r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7][:28], r[8], r[9][:60]))


if __name__ == '__main__':
    main()
