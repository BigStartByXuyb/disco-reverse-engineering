#!/usr/bin/env python3
"""
notion-sync.py — 把仓库 docs 单向镜像到 Notion。

方向：仓库 -> Notion（单向，禁止反向）。
幂等：按文件 sha256 判断是否需要重同步；未变的文件跳过。
认证：优先读环境变量 NOTION_TOKEN，未设置时回退到 `ntn auth token`。

用法：
    python tools/notion-sync.py --dry-run     # 只列出将要同步的文件
    python tools/notion-sync.py               # 执行同步
    python tools/notion-sync.py --force       # 忽略哈希，全量重同步
"""

import sys, os, re, json, time, hashlib, argparse, subprocess
import urllib.request, urllib.error, urllib.parse

ROOT_PAGE = os.environ.get('NOTION_ROOT_PAGE', '4016f59e-c8ba-8159-bde0-eebbb26d4b36')
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STATE_FILE = os.path.join(REPO_ROOT, '.notion-sync-state.json')
REPO_URL = 'https://github.com/BigStartByXuyb/disco-reverse-engineering'

DOCS = [
    ('01 · 快速接手（AGENTS）',               'AGENTS.md'),
    ('02 · 施工日志索引（00-INDEX）',         'docs/JOURNAL/00-INDEX.md'),
    ('03 · 平台与架构（SDF / Decos）',        'docs/SDF-ARCHITECTURE.md'),
    ('04 · 配置层 vs 业务层',                 'docs/CONFIG-VS-CODE.md'),
    ('05 · Notion 与 Agent 协作',             'docs/NOTION-SETUP.md'),
    ('06 · 施工记录 2026-10-16 离线版跑通',    'docs/JOURNAL/2026-10-16-离线版跑通.md'),
    ('07 · 施工记录 2026-10-21~22 架构与DMB', 'docs/JOURNAL/2026-10-21-架构与DMB取证.md'),
    ('08 · 施工日志模板',                     'docs/JOURNAL/TEMPLATE.md'),
]


# ---------------- auth / api ----------------
def get_token():
    tok = os.environ.get('NOTION_TOKEN', '').strip()
    if tok:
        return tok
    out = subprocess.run(['ntn', 'auth', 'token'], capture_output=True, text=True,
                         shell=True, encoding='utf-8', errors='replace')
    raw = (out.stdout or '').strip().splitlines()
    if not raw:
        raise SystemExit('no NOTION_TOKEN and `ntn auth token` returned nothing')
    m = re.search(r'(ntn_[A-Za-z0-9_\-]+|secret_[A-Za-z0-9_\-]+|[A-Za-z0-9_\-]{40,})', raw[-1])
    return m.group(1) if m else raw[-1].strip()


TOKEN = get_token()


def api(method, path, body=None, version='2022-06-28', retries=7):
    """带重试的 API 调用。网络层错误（SSL/超时）指数退避重试；HTTP 4xx 直接抛出。"""
    data = json.dumps(body).encode('utf-8') if body is not None else None
    last = None
    for attempt in range(retries):
        req = urllib.request.Request('https://api.notion.com/v1' + path, data=data, method=method,
                                     headers={'Authorization': 'Bearer ' + TOKEN,
                                              'Notion-Version': version,
                                              'Content-Type': 'application/json'})
        try:
            with urllib.request.urlopen(req, timeout=90) as r:
                return json.loads(r.read().decode('utf-8'))
        except urllib.error.HTTPError as e:
            code = e.code
            msg = e.read().decode('utf-8', 'replace')[:400]
            if code == 429 or 500 <= code < 600:
                last = f'HTTP {code}: {msg}'
                time.sleep(3 * (attempt + 1))
                continue
            raise RuntimeError(f'{method} {path} -> HTTP {code}: {msg}')
        except Exception as e:
            last = f'{type(e).__name__}: {e}'
            time.sleep(2 * (attempt + 1))
    raise RuntimeError(f'{method} {path} failed after {retries} retries: {last}')


# ---------------- markdown -> blocks ----------------
INLINE = re.compile(r'(\*\*.+?\*\*|`[^`]+`|\[[^\]]+\]\([^)]+\))')

LANG_MAP = {
    'powershell': 'shell', 'pwsh': 'shell', 'ps1': 'shell', 'ps': 'shell',
    'bash': 'bash', 'sh': 'bash', 'shell': 'shell', 'console': 'shell',
    'python': 'python', 'py': 'python',
    'js': 'javascript', 'javascript': 'javascript',
    'ts': 'typescript', 'typescript': 'typescript',
    'json': 'json', 'xml': 'xml', 'html': 'html', 'css': 'css',
    'c': 'c', 'cpp': 'c++', 'c++': 'c++', 'csharp': 'c#', 'cs': 'c#',
    'sql': 'sql', 'diff': 'diff', 'yaml': 'yaml', 'yml': 'yaml',
    'markdown': 'markdown', 'md': 'markdown', 'plain text': 'plain text',
}


def norm_lang(x):
    return LANG_MAP.get((x or '').strip().lower(), 'plain text')


def rt(text, bold=False, code=False, link=None):
    x = {'type': 'text', 'text': {'content': text[:1900]},
         'annotations': {'bold': bold, 'code': code}}
    if link:
        x['text']['link'] = {'url': link}
    return x


def inline(text):
    out = []
    for part in INLINE.split(text):
        if not part:
            continue
        if part.startswith('**') and part.endswith('**') and len(part) > 4:
            out.append(rt(part[2:-2], bold=True))
        elif part.startswith('`') and part.endswith('`') and len(part) > 2:
            out.append(rt(part[1:-1], code=True))
        elif part.startswith('[') and '](' in part:
            m = re.match(r'\[([^\]]+)\]\(([^)]+)\)', part)
            out.append(rt(m.group(1), link=m.group(2)) if m else rt(part))
        else:
            out.append(rt(part))
    return out or [rt('')]


def blk(kind, rich=None, extra=None):
    b = {'object': 'block', 'type': kind, kind: {}}
    if rich is not None:
        b[kind]['rich_text'] = rich
    if extra:
        b[kind].update(extra)
    return b


def md_to_blocks(md):
    blocks, lines, i, table = [], md.replace('\r\n', '\n').split('\n'), 0, []

    def flush():
        nonlocal table
        if table:
            blocks.append(blk('code', [rt('\n'.join(table))], {'language': 'plain text'}))
            table = []

    while i < len(lines):
        line = lines[i]
        if line.strip().startswith('```'):
            flush()
            lang = norm_lang(line.strip()[3:])
            i += 1
            buf = []
            while i < len(lines) and not lines[i].strip().startswith('```'):
                buf.append(lines[i]); i += 1
            i += 1
            blocks.append(blk('code', [rt('\n'.join(buf))], {'language': lang}))
            continue

        s = line.strip()
        if s.startswith('|') and s.endswith('|'):
            if not re.fullmatch(r'\|[\s:\-\|]+\|', s):
                table.append(s)
            i += 1
            continue
        flush()

        if not s:
            i += 1
            continue
        if re.fullmatch(r'-{3,}', s):
            blocks.append({'object': 'block', 'type': 'divider', 'divider': {}})
        elif s.startswith('### '):
            blocks.append(blk('heading_3', inline(s[4:])))
        elif s.startswith('## '):
            blocks.append(blk('heading_2', inline(s[3:])))
        elif s.startswith('# '):
            blocks.append(blk('heading_1', inline(s[2:])))
        elif s.startswith('> '):
            blocks.append(blk('quote', inline(s[2:])))
        elif re.match(r'^[-*] ', s):
            blocks.append(blk('bulleted_list_item', inline(s[2:])))
        elif re.match(r'^\d+\. ', s):
            blocks.append(blk('numbered_list_item', inline(re.sub(r'^\d+\. ', '', s))))
        else:
            blocks.append(blk('paragraph', inline(s)))
        i += 1

    flush()
    return blocks


# ---------------- notion ops ----------------
def list_children(pid):
    out, cursor = [], None
    while True:
        p = f'/blocks/{pid}/children?page_size=100'
        if cursor:
            p += '&start_cursor=' + cursor
        d = api('GET', p)
        out.extend(d.get('results', []))
        if not d.get('has_more'):
            return out
        cursor = d.get('next_cursor')


def find_child_page(title):
    for b in list_children(ROOT_PAGE):
        if b['type'] == 'child_page' and b['child_page']['title'] == title:
            return b['id']
    return None


def append_blocks(pid, blocks):
    while blocks:
        chunk, blocks = blocks[:90], blocks[90:]
        api('PATCH', f'/blocks/{pid}/children', {'children': chunk})


def upsert(title, md_text, dry=False):
    blocks = md_to_blocks(md_text)
    pid = find_child_page(title)
    if pid is None:
        if dry:
            print(f'  [create] {title}  ({len(blocks)} blocks)')
            return 'create'
        page = api('POST', '/pages', {
            'parent': {'page_id': ROOT_PAGE},
            'properties': {'title': {'title': [rt(title)]}},
            'children': blocks[:90],
        })
        append_blocks(page['id'], blocks[90:])
        print(f'  [created] {title}  ({len(blocks)} blocks)')
        return 'create'

    if dry:
        print(f'  [update] {title}  ({len(blocks)} blocks)')
        return 'update'

    # 顺序很重要：先补新内容，再删旧内容。
    # 若中途失败，页面会残留重复内容（可读），而不是被清空。
    old = list_children(pid)
    append_blocks(pid, blocks)
    for b in old:
        try:
            api('DELETE', f"/blocks/{b['id']}")
        except RuntimeError:
            pass
    print(f'  [updated] {title}  (补 {len(blocks)} 删 {len(old)})')
    return 'update'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--force', action='store_true')
    ap.add_argument('--only', default='', help='仅同步标题或路径包含该子串的条目')
    args = ap.parse_args()

    docs = DOCS
    if args.only:
        docs = [d for d in docs if args.only in d[0] or args.only in d[1]]
        if not docs:
            raise SystemExit(f'no doc matched --only {args.only!r}')

    state = {}
    if os.path.exists(STATE_FILE):
        state = json.load(open(STATE_FILE, encoding='utf-8'))

    changed, new_state = [], dict(state)
    for title, rel in docs:
        p = os.path.join(REPO_ROOT, rel)
        if not os.path.exists(p):
            print(f'  [skip] {rel} (missing)')
            continue
        h = hashlib.sha256(open(p, 'rb').read()).hexdigest()
        new_state[rel] = h
        if args.force or state.get(rel) != h:
            changed.append((title, rel))

    if not changed:
        print('no changes')
        return

    print(f'{len(changed)} file(s) to sync:')
    for title, rel in changed:
        md = open(os.path.join(REPO_ROOT, rel), encoding='utf-8').read()
        upsert(title, md, dry=args.dry_run)

    if not args.dry_run:
        json.dump(new_state, open(STATE_FILE, 'w', encoding='utf-8'),
                  ensure_ascii=False, indent=1, sort_keys=True)
        print(f'state written: {STATE_FILE}')


if __name__ == '__main__':
    main()
