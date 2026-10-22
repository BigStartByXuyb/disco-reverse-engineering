import sys, os, re, json, subprocess, urllib.request, urllib.error
sys.stdout.reconfigure(encoding='utf-8')

ROOT_PAGE = '4016f59e-c8ba-8159-bde0-eebbb26d4b36'
REPO = r'D:\DISCO\repo'

DOCS = [
    ('01 · 快速接手（AGENTS）',              os.path.join(REPO, 'AGENTS.md')),
    ('02 · 施工日志索引（00-INDEX）',        os.path.join(REPO, 'docs', 'JOURNAL', '00-INDEX.md')),
    ('03 · 平台与架构（SDF / Decos）',       os.path.join(REPO, 'docs', 'SDF-ARCHITECTURE.md')),
    ('04 · 配置层 vs 业务层',                os.path.join(REPO, 'docs', 'CONFIG-VS-CODE.md')),
    ('05 · Notion 与 Agent 协作',            os.path.join(REPO, 'docs', 'NOTION-SETUP.md')),
    ('06 · 施工记录 2026-10-16 离线版跑通',   os.path.join(REPO, 'docs', 'JOURNAL', '2026-10-16-离线版跑通.md')),
    ('07 · 施工记录 2026-10-21~22 架构与DMB', os.path.join(REPO, 'docs', 'JOURNAL', '2026-10-21-架构与DMB取证.md')),
    ('08 · 施工日志模板',                     os.path.join(REPO, 'docs', 'JOURNAL', 'TEMPLATE.md')),
]


def get_token():
    out = subprocess.run(['ntn', 'auth', 'token'], capture_output=True, text=True,
                         shell=True, encoding='utf-8', errors='replace')
    raw = (out.stdout or '').strip()
    if not raw:
        raise SystemExit('ntn auth token 返回空：' + repr(out.stderr[:200]))
    # 取最后一行里形如 token 的部分
    line = raw.splitlines()[-1].strip()
    m = re.search(r'(ntn_[A-Za-z0-9_\-]+|secret_[A-Za-z0-9_\-]+|[A-Za-z0-9_\-]{40,})', line)
    return m.group(1) if m else line


TOKEN = get_token()
API = 'https://api.notion.com/v1'


def api(method, path, body=None):
    data = json.dumps(body).encode('utf-8') if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method, headers={
        'Authorization': 'Bearer ' + TOKEN,
        'Notion-Version': '2022-06-28',
        'Content-Type': 'application/json',
    })
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read().decode('utf-8'))
    except urllib.error.HTTPError as e:
        body_txt = e.read().decode('utf-8', 'replace')[:400]
        raise RuntimeError(f'{method} {path} -> HTTP {e.code}: {body_txt}')


# ---------- Markdown -> Notion blocks ----------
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


def rt(text, bold=False, code=False):
    text = text[:1900]
    return {'type': 'text', 'text': {'content': text},
            'annotations': {'bold': bold, 'code': code}}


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
            if m:
                out.append({'type': 'text',
                            'text': {'content': m.group(1)[:1900], 'link': {'url': m.group(2)}}})
            else:
                out.append(rt(part))
        else:
            out.append(rt(part))
    return out or [rt('')]


def block(kind, rich=None, extra=None):
    b = {'object': 'block', 'type': kind, kind: {}}
    if rich is not None:
        b[kind]['rich_text'] = rich
    if extra:
        b[kind].update(extra)
    return b


def md_to_blocks(md):
    blocks = []
    lines = md.replace('\r\n', '\n').split('\n')
    i = 0
    table_buf = []

    def flush_table():
        nonlocal table_buf
        if table_buf:
            blocks.append(block('code', [rt('\n'.join(table_buf))],
                                {'language': 'plain text'}))
            table_buf = []

    while i < len(lines):
        line = lines[i]

        if line.strip().startswith('```'):
            flush_table()
            lang = norm_lang(line.strip()[3:])
            i += 1
            buf = []
            while i < len(lines) and not lines[i].strip().startswith('```'):
                buf.append(lines[i])
                i += 1
            i += 1
            blocks.append(block('code', [rt('\n'.join(buf))], {'language': lang}))
            continue

        s = line.strip()

        if s.startswith('|') and s.endswith('|'):
            if not re.fullmatch(r'\|[\s:\-\|]+\|', s):
                table_buf.append(s)
            i += 1
            continue
        else:
            flush_table()

        if not s:
            i += 1
            continue

        if re.fullmatch(r'-{3,}', s):
            blocks.append({'object': 'block', 'type': 'divider', 'divider': {}})
        elif s.startswith('### '):
            blocks.append(block('heading_3', inline(s[4:])))
        elif s.startswith('## '):
            blocks.append(block('heading_2', inline(s[3:])))
        elif s.startswith('# '):
            blocks.append(block('heading_1', inline(s[2:])))
        elif s.startswith('> '):
            blocks.append(block('quote', inline(s[2:])))
        elif re.match(r'^[-*] ', s):
            blocks.append(block('bulleted_list_item', inline(s[2:])))
        elif re.match(r'^\d+\. ', s):
            blocks.append(block('numbered_list_item', inline(re.sub(r'^\d+\. ', '', s))))
        else:
            blocks.append(block('paragraph', inline(s)))
        i += 1

    flush_table()
    return blocks


def create_page(parent_id, title, blocks):
    first, rest = blocks[:90], blocks[90:]
    body = {
        'parent': {'page_id': parent_id},
        'properties': {'title': {'title': [rt(title)]}},
        'children': first,
    }
    page = api('POST', '/pages', body)
    pid = page['id']
    while rest:
        chunk, rest = rest[:90], rest[90:]
        api('PATCH', f'/blocks/{pid}/children', {'children': chunk})
    return pid, len(blocks)


ok = fail = 0
SKIP = {
    '01 · 快速接手（AGENTS）',
    '05 · Notion 与 Agent 协作',
    '06 · 施工记录 2026-10-16 离线版跑通',
    '07 · 施工记录 2026-10-21~22 架构与DMB',
    '08 · 施工日志模板',
}
for title, path in DOCS:
    if title in SKIP:
        continue
    if not os.path.exists(path):
        print(f'  SKIP  {title}  (文件不存在)')
        continue
    md = open(path, 'r', encoding='utf-8').read()
    try:
        blocks = md_to_blocks(md)
        pid, n = create_page(ROOT_PAGE, title, blocks)
        ok += 1
        print(f'  OK    {title}   {n} blocks   {pid}')
    except Exception as e:
        fail += 1
        print(f'  FAIL  {title}   {e}')

print(f'\n完成：{ok} 成功 / {fail} 失败')
