# -*- coding: utf-8 -*-
"""
sdflib.py —— DISCO 屏幕定义（.sds / .sdm / .sdf）与数据（.dat）的解析与渲染。

格式来源：全部实测自 D:\DISCO\6000\cver\360 下的原始文件（纯文本、cp932、CRLF）。

坐标：控件行的 (x, y, w, h) 是【绝对屏幕坐标】。
      依据：BASIC.sds 里 ^L52,^L51,775,96 / ^L53,^L52,880,96 / ^L54,^L53,930,96
      是左右并排的一排，若 x 相对父级则绝对位置会累加到 1655、2585（越界）。
      父级字段只表示分组/层级/可见性，不做坐标累加。
画布：1266 x 841（BASIC.sds / MAKER1.sds / BASIC.sdm 三者的右下角一致）。

控件字段（前 6 个是通用的，其余按类型）：
      0 父级   1 x   2 y   3 w   4 h   5 文本   6 字体   7… 类型相关
"""
import os
import re
import sys

sys.stdout.reconfigure(encoding='utf-8')

ROOT = r'D:\DISCO\6000\cver\360'
SDFDIR = os.path.join(ROOT, 'sdf')
CANVAS_W, CANVAS_H = 1266, 841

# ---------------------------------------------------------------- .dat 变量表

_ASSIGN_ARRAY = re.compile(r'^([A-Za-z_]\w*)\s*\[\s*(\d*)\s*\]\s*=\s*(.*)$')
_ASSIGN_SCALAR = re.compile(r'^([A-Za-z_]\w*)\s*=\s*(.*)$')
_SECTION = re.compile(r'^@([A-Z_]+)\s*$')


def read_text(path):
    b = open(path, 'rb').read()
    for enc in ('cp932', 'utf-8-sig', 'utf-8', 'gbk'):
        try:
            return b.decode(enc)
        except Exception:
            pass
    return b.decode('cp932', 'replace')


def _parse_value(raw):
    """返回 (kind, value)：kind ∈ {'str','num','list'}"""
    s = raw.strip()
    # 去掉行尾的 $Now / $MM 之类"写到哪"的标记
    body = s
    tail = ''
    m = re.search(r'\s+(\$[A-Za-z_]\w*)\s*$', body)
    if m:
        tail = m.group(1)
        body = body[:m.start()].strip()
    if body.startswith('{'):
        inner = body.strip('{}').strip()
        vals = [v.strip() for v in inner.split(',') if v.strip() != '']
        return ('list', vals, tail)
    if body.startswith('"'):
        mm = re.match(r'^"((?:[^"]|"")*)"', body)
        return ('str', (mm.group(1) if mm else body.strip('"')), tail)
    if re.match(r'^[-+]?[\d.]+$', body):
        return ('num', body, tail)
    if body == '':
        return ('str', '', tail)
    return ('other', body, tail)


def load_dat_store(verbose=False):
    """
    扫全部 .dat，单趟收集：
      - 标量  NAME = 值
      - 数组  NAME[N] = 值   /   NAME[] = { a, b, c }
    语种段：只取一个语种（默认 T_CHINESE，其次 JAPANESE）。
    返回 {'scalar': {...}, 'array': {name: {idx: val}}, 'arr_len': {...}}
    """
    files = []
    for dp, _, fs in os.walk(ROOT):
        for f in fs:
            if f.lower().endswith('.dat') and os.path.getsize(os.path.join(dp, f)) > 0:
                files.append(os.path.join(dp, f))
    files.sort()

    LANG_ORDER = ('T_CHINESE', 'JAPANESE', 'ENGLISH', 'S_CHINESE', 'KOREAN')
    scalars = {}
    arrays = {}
    arr_len = {}

    for p in files:
        t = read_text(p)
        lang = None
        for line in t.splitlines():
            s = line.strip()
            if not s or s.startswith(';') or s.startswith('?'):
                continue
            ms = _SECTION.match(s)
            if ms:
                lang = ms.group(1)
                continue
            if lang and lang not in LANG_ORDER:
                continue
            ma = _ASSIGN_ARRAY.match(s)
            if ma:
                name, idx, rest = ma.group(1), ma.group(2), ma.group(3)
                if idx == '':
                    # NAME[] = { a, b, c }  整体定义
                    k, v, _ = _parse_value(rest)
                    if k == 'list':
                        d = arrays.setdefault(name, {})
                        for i, x in enumerate(v):
                            _, vv, _ = _parse_value(x)
                            d[i] = vv
                        arr_len[name] = max(arr_len.get(name, 0), len(v))
                else:
                    # NAME[3] = value    单元素（.dat 里最常见的形式）
                    _, v, _ = _parse_value(rest)
                    i = int(idx)
                    arrays.setdefault(name, {})[i] = v
                    if i + 1 > arr_len.get(name, 0):
                        arr_len[name] = i + 1
                continue
            m = _ASSIGN_SCALAR.match(s)
            if m:
                name, rest = m.group(1), m.group(2)
                k, v, _ = _parse_value(rest)
                if k in ('str', 'num', 'other'):
                    scalars.setdefault(name, v)

    if verbose:
        print('  .dat 文件 %d 个：标量 %d，数组 %d' % (len(files), len(scalars), len(arrays)))
    return {'scalar': scalars, 'array': arrays, 'arr_len': arr_len}


# ---------------------------------------------------------------- 控件行解析

_WIDGET = re.compile(r'^\s*(\^[A-Za-z0-9_]+)\s*,(.*)$')
_CTRL = re.compile(r'^\s*\?(\w+)\s*(.*)$')


def split_fields(rest):
    out, cur, inq = [], '', False
    for ch in rest:
        if ch == '"':
            inq = not inq
            cur += ch
        elif ch == ',' and not inq:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
    out.append(cur.strip())
    return out


def unquote(s):
    s = (s or '').strip()
    if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
        return s[1:-1]
    return s


def parse_screen_file(path):
    """把一个 .sdf/.sds/.sdm 拆成 {section_name: [条目]}，条目是 ('w', dict) 或 ('raw', str)。"""
    t = read_text(path)
    sections = {}
    cur = None
    for line in t.splitlines():
        s = line.strip()
        if not s or s.startswith('!'):
            continue
        if s.startswith('@'):
            cur = s[1:].split()[0].upper()
            sections.setdefault(cur, [])
            continue
        if cur is None:
            continue
        m = _WIDGET.match(line)
        if m:
            wid = m.group(1)
            f = split_fields(m.group(2))
            sections[cur].append(('w', {'id': wid, 'f': f, 'raw': s}))
        else:
            sections[cur].append(('raw', s))
    return sections


# ---------------------------------------------------------------- 条件求值

def eval_cond(expr, store):
    """支持 SCMP / NCMP / NNCP / SNCP 的组合，以及 && / ||。
    未定义的变量按空串处理。"""
    expr = expr.strip()
    # 先按 || 拆，再按 && 拆
    def atom(e):
        e = e.strip()
        m = re.match(r'^(SCMP|NCMP|SNCP|NNCP|BCMP)\s+(\S+)\s*(\S*)\s*$', e)
        if m:
            op, a, b = m.group(1), m.group(2), m.group(3)
            left = store.get(a, store.get(a.lstrip('$#'), ''))
            right = b.strip('"')
            if op in ('SCMP', 'SNCP'):
                return str(left) == str(right)
            try:
                return float(left) == float(right)
            except Exception:
                return str(left) == str(right)
        if e.startswith('!'):
            return not atom(e[1:])
        # 裸变量名：非空即真
        v = store.get(e.lstrip('$#').strip('"'), '')
        return str(v) not in ('', '0')
    for part in expr.split('||'):
        if not part.strip():
            continue
        ok = True
        for sub in part.split('&&'):
            if not atom(sub):
                ok = False
                break
        if ok:
            return True
    return False


def apply_cond(entries, store):
    """把 ?if/?else/?endif 展开，返回保留的条目。"""
    out = []
    stack = []          # 每层：{'taken':bool,'active':bool}
    for kind, val in entries:
        if kind == 'raw':
            s = val.strip()
            m = _CTRL.match(s)
            if m:
                kw, rest = m.group(1).lower(), m.group(2)
                if kw == 'if':
                    c = eval_cond(rest, store)
                    stack.append({'taken': c, 'active': c})
                    continue
                if kw in ('elif', 'elseif'):
                    if stack:
                        top = stack[-1]
                        if top['taken']:
                            top['active'] = False
                        else:
                            c = eval_cond(rest, store)
                            top['taken'] = top['taken'] or c
                            top['active'] = c
                    continue
                if kw == 'else':
                    if stack:
                        top = stack[-1]
                        top['active'] = not top['taken']
                        top['taken'] = True
                    continue
                if kw == 'endif':
                    if stack:
                        stack.pop()
                    continue
            if stack and not all(x['active'] for x in stack):
                continue
            out.append((kind, val))
            continue
        if stack and not all(x['active'] for x in stack):
            continue
        out.append((kind, val))
    return out


# ---------------------------------------------------------------- 文本取值

_NEEDS_LOOKUP = re.compile(r'^\$?[A-Za-z_][\w.\[\]]*$')


_SPECIAL = {
    '&DateTime': lambda: __import__('datetime').datetime.now().strftime('%Y/%m/%d %H:%M:%S'),
    '&Date': lambda: __import__('datetime').datetime.now().strftime('%Y/%m/%d'),
    '&Time': lambda: __import__('datetime').datetime.now().strftime('%H:%M:%S'),
}


def _lookup(name, idx, store):
    """name 可能带 [i] / [#VAR] / [$VAR] 形式的下标。"""
    if idx is not None:
        idx = idx.strip()
        if idx.startswith('#') or idx.startswith('$'):
            inner, _ = resolve_text(idx, store)
            try:
                idx = int(float(inner))
            except Exception:
                return '', True
        else:
            try:
                idx = int(idx)
            except Exception:
                return '', True
        arr = store['array'].get(name)
        if arr is None:
            return '', True
        v = arr.get(idx)
        return ('', True) if v is None else (str(v), False)
    arr = store['array'].get(name)
    if arr is not None:
        return str(store['arr_len'].get(name, len(arr))), False
    v = store['scalar'].get(name)
    if v is None:
        return '', True
    return str(v), False


_IDX_RE = re.compile(r'^\$?([A-Za-z_]\w*)\s*(?:\[\s*([^\]]*)\s*\])?\s*$')


def resolve_text(raw, store):
    """把控件上的文本字段翻成能显示的字符串。返回 (text, is_missing)。"""
    s = (raw or '').strip()
    if s == '':
        return '', False
    if s.startswith('"'):
        return unquote(s), False
    if s in _SPECIAL:
        return _SPECIAL[s](), False
    if s.startswith('&'):
        # &Name：引擎运行时填的"当前值"，没有真机数据 ⇒ 画成占位短横
        return '—', True
    m = _IDX_RE.match(s)
    if m:
        return _lookup(m.group(1), m.group(2), store)
    return s, False


# ---------------------------------------------------------------- 渲染

def _font(size, bold=False):
    from PIL import ImageFont
    path = 'C:/Windows/Fonts/msyh.ttc' if not bold else 'C:/Windows/Fonts/msyhbd.ttc'
    try:
        return ImageFont.truetype(path, size)
    except Exception:
        return ImageFont.load_default()


FONT_SIZE = {
    'FONT0': 12, 'FONT1': 13, 'FONT2': 14, 'FONT3': 15, 'FONT4': 18, 'FONT5': 16,
    'FONT6': 14, 'FONT7': 14, 'FONT8': 14, 'FONT9': 14, 'FONT10': 14,
    'FONT11': 14, 'FONT12': 13, 'FONT13': 13,
}


def _fs(fontname):
    return FONT_SIZE.get((fontname or '').upper(), 13)


COLOR_NAMES = {
    'NBK': (0, 0, 0), 'BK': (0, 0, 0), 'WH': (255, 255, 255),
    'RED': (200, 0, 0), 'GRN': (0, 140, 0), 'BLU': (0, 0, 200),
    'YEL': (200, 160, 0), 'GRY': (128, 128, 128), 'RGB': (0, 0, 0),
}


def render(screen_path, store, out_png, show_missing=True):
    from PIL import Image, ImageDraw
    secs = parse_screen_file(screen_path)
    ini = {}
    for kind, val in secs.get('INIT', []):
        if kind == 'raw' and '=' in val:
            k, v = val.split('=', 1)
            ini[k.strip().upper()] = v.strip()

    layers = []
    # 1) 状态栏版面
    sds = ini.get('STATUS')
    if sds:
        p = os.path.join(SDFDIR, sds)
        if os.path.exists(p):
            layers.append(('STATUS ' + sds, parse_screen_file(p)))
    # 2) 菜单键条
    sdm = ini.get('MENUKEY')
    if sdm:
        p = os.path.join(SDFDIR, sdm)
        if os.path.exists(p):
            layers.append(('MENUKEY ' + sdm, parse_screen_file(p)))
    # 3) 屏自己的各段
    layers.append((os.path.basename(screen_path), secs))

    img = Image.new('RGB', (CANVAS_W, CANVAS_H), (232, 232, 232))
    d = ImageDraw.Draw(img)
    stats = {'w': 0, 'text': 0, 'missing': 0, 'unknown': 0}

    for label, sc in layers:
        for secname, entries in sc.items():
            if secname in ('INIT', 'MAIN', 'FKEY', 'END', 'MACRO'):
                # MAIN/FKEY 是行为，不画；FIELD* 才画
                continue
            if not secname.startswith('FIELD'):
                continue
            # 只画一个语种：COMMON 与 当前语种
            if secname not in ('FIELD', 'FIELD.COMMON'):
                continue
            for kind, val in apply_cond(entries, store):
                if kind != 'w':
                    continue
                w = val
                f = w['f'] + [''] * 24
                wid = w['id']
                letter = re.match(r'\^([A-Za-z]*)', wid).group(1).upper()
                try:
                    x, y, ww, hh = int(f[1]), int(f[2]), int(f[3]), int(f[4])
                except Exception:
                    stats['unknown'] += 1
                    continue
                txt, miss = resolve_text(f[5], store)
                if miss:
                    stats['missing'] += 1
                stats['w'] += 1

                if letter == 'L':
                    # 标签：空文本 + 细长 → 当分隔线
                    if txt == '' and (ww <= 3 or hh <= 3):
                        d.rectangle([x, y, x + ww - 1, y + hh - 1], fill=(128, 128, 128))
                        continue
                    if txt:
                        d.text((x + 2, y + max(0, (hh - _fs(f[6])) // 2 - 1)), txt,
                               font=_font(_fs(f[6])), fill=(0, 0, 0))
                        stats['text'] += 1
                    else:
                        d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(180, 180, 180))
                elif letter == 'T':
                    d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(90, 90, 90), fill=(255, 255, 255))
                    if txt:
                        d.text((x + 3, y + max(0, (hh - _fs('FONT12')) // 2 - 1)), txt,
                               font=_font(_fs('FONT12')), fill=(0, 0, 0))
                        stats['text'] += 1
                elif letter == 'B':
                    d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(60, 60, 60), fill=(210, 214, 220))
                    if txt:
                        d.text((x + 4, y + max(0, (hh - _fs(f[6])) // 2 - 1)), txt,
                               font=_font(_fs(f[6])), fill=(0, 0, 0))
                        stats['text'] += 1
                elif letter == 'K':
                    d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(60, 60, 60), fill=(255, 255, 255))
                elif letter == 'O':
                    d.ellipse([x, y, x + ww - 1, y + hh - 1], outline=(60, 60, 60), fill=(255, 255, 255))
                    if txt:
                        d.text((x + ww + 4, y + 1), txt, font=_font(13), fill=(0, 0, 0))
                        stats['text'] += 1
                elif letter == 'C':
                    d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(60, 60, 60), fill=(255, 255, 255))
                    if txt:
                        d.text((x + 3, y + 2), txt, font=_font(13), fill=(0, 0, 0))
                        stats['text'] += 1
                elif letter == 'F':
                    d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(150, 150, 150))
                elif letter == 'I':
                    d.rectangle([x, y, x + ww - 1, y + hh - 1], outline=(120, 120, 120), fill=(200, 200, 200))
                else:
                    stats['unknown'] += 1

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    img.save(out_png)
    return stats, ini


if __name__ == '__main__':
    store = load_dat_store()
    print('变量：标量 %d，数组 %d' % (len(store['scalar']), len(store['array'])))
