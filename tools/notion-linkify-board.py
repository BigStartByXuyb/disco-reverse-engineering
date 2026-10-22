import sys, json, re, subprocess, urllib.request, urllib.error, urllib.parse
sys.stdout.reconfigure(encoding='utf-8')

DB = '4016f59e-c8ba-812c-8d81-f8da26691c3a'
REPO = 'https://github.com/BigStartByXuyb/disco-reverse-engineering'
BLOB = REPO + '/blob/main/'
TREE = REPO + '/tree/main/'

NOTION = {
    'root':  'https://app.notion.com/p/DISCO-4016f59ec8ba8159bde0eebbb26d4b36',
    'board': 'https://app.notion.com/p/4016f59ec8ba812c8d81f8da26691c3a',
}


def get_token():
    out = subprocess.run(['ntn', 'auth', 'token'], capture_output=True, text=True,
                         shell=True, encoding='utf-8', errors='replace')
    raw = (out.stdout or '').strip().splitlines()[-1]
    m = re.search(r'(ntn_[A-Za-z0-9_\-]+|secret_[A-Za-z0-9_\-]+|[A-Za-z0-9_\-]{40,})', raw)
    return m.group(1) if m else raw


TOKEN = get_token()


def api(method, path, body=None):
    data = json.dumps(body).encode('utf-8') if body is not None else None
    req = urllib.request.Request('https://api.notion.com/v1' + path, data=data, method=method,
                                 headers={'Authorization': 'Bearer ' + TOKEN,
                                          'Notion-Version': '2022-06-28',
                                          'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read().decode('utf-8'))
    except urllib.error.HTTPError as e:
        return {'__error__': f'HTTP {e.code}: ' + e.read().decode('utf-8', 'replace')[:300]}


def enc(path):
    return urllib.parse.quote(path)


def link(label, url):
    return {'type': 'text', 'text': {'content': label, 'link': {'url': url}}}


def plain(s):
    return {'type': 'text', 'text': {'content': s}}


# 标题关键词 -> (关联文件链接列表, 卡片正文段落)
META = {
    '2026-10-16': (
        [('docs/离线版-问题清单与启动器改进.md', BLOB + enc('docs/离线版-问题清单与启动器改进.md')),
         ('tools/offline-launcher/', TREE + enc('tools/offline-launcher')),
         ('docs/JOURNAL/2026-10-16-离线版跑通.md', BLOB + enc('docs/JOURNAL/2026-10-16-离线版跑通.md'))],
        ['结论：x86 ACE 缺失导致 LogDB.Compact.Finished 永不置位，启动屏卡死；',
         '以命名事件桩绕过，未修改任何原厂文件，跑出中文主菜单。',
         '代价：日志/历史数据库不可用。']),

    '2026-10-21': (
        [('docs/SDF-ARCHITECTURE.md', BLOB + enc('docs/SDF-ARCHITECTURE.md')),
         ('docs/CONFIG-VS-CODE.md', BLOB + enc('docs/CONFIG-VS-CODE.md')),
         ('docs/JOURNAL/2026-10-21-架构与DMB取证.md', BLOB + enc('docs/JOURNAL/2026-10-21-架构与DMB取证.md'))],
        ['结论：DMB 为小端 SuperH-3 机器码（序言 E6 2F 22 4F 命中 120/532/29/40，大端全 0）。',
         '停在反编译入口：无 SH 板卡，无法验证运行行为。',
         '重启入口：从 dsbin/LightDrv.DMB（42 KB）入手。']),

    '多语言': (
        [('docs/SDF-ARCHITECTURE.md §5', BLOB + enc('docs/SDF-ARCHITECTURE.md')),
         ('docs/sdf-lang-geom-diff.csv', BLOB + enc('docs/sdf-lang-geom-diff.csv'))],
        ['结论：单个 .sdf 内含 5 个 @FIELD.* 段 + COMMON；按 $LANG 选定，运行时零计算。',
         '一个文件混用 4 种编码（cp932 / GBK / Big5 / EUC-KR），另存 UTF-8 会同时破坏四段。',
         '布局差异：834 个可比文件中 85 个存在语言段差异。']),

    '配置层': (
        [('docs/CONFIG-VS-CODE.md', BLOB + enc('docs/CONFIG-VS-CODE.md'))],
        ['结论：配置语言共 46 个动词，无算术、无循环、无数据结构。',
         '配置调用 4835 次，涉及 131 个模块 / 755 种命令组合，全部为命令字符串。',
         '被调函数逐个命中 CMN.dll 导出表（328 个导出）。']),

    'Notion': (
        [('docs/NOTION-SETUP.md', BLOB + enc('docs/NOTION-SETUP.md')),
         ('skills/notion-journal/SKILL.md', BLOB + enc('skills/notion-journal/SKILL.md')),
         ('仓库根目录', REPO),
         ('Notion 作战室', NOTION['root']),
         ('Notion 看板', NOTION['board'])],
        ['三条通道：Claude Code plugin（6 skills + 1 MCP）、ntn CLI、Codex MCP。',
         'Codex 侧必须写入三份 config，启动器会用变体覆盖 config.toml。',
         '同步规则：仅允许仓库 → Notion 单向。']),

    '.DFD': (
        [('仓库根目录', REPO)],
        ['状态：未开始。下一步工作项。',
         '输入：C:\\Disco\\6000\\cver\\360\\dev\\*.DFD 与 ddf\\*.ddf（含日/中/英三语注释）。']),
}


def rts_for(pairs):
    out = []
    for i, (label, url) in enumerate(pairs):
        if i:
            out.append(plain('  ｜  '))
        out.append(link(label, url))
    return out


q = api('POST', f'/databases/{DB}/query', {'page_size': 100})
if '__error__' in q:
    print('query failed:', q['__error__'])
    sys.exit(1)

for page in q.get('results', []):
    pid = page['id']
    props = page.get('properties', {})
    title = ''.join(x.get('plain_text', '') for x in props.get('标题', {}).get('title', []))
    meta = None
    for k, v in META.items():
        if k in title:
            meta = v
            break
    if not meta:
        print('  skip (no meta):', title)
        continue
    pairs, body_paras = meta

    upd = api('PATCH', f'/pages/{pid}', {'properties': {
        '关联文件': {'rich_text': rts_for(pairs)}
    }})
    if '__error__' in upd:
        print('  FAIL prop:', title, upd['__error__'])
        continue

    kids = [{'object': 'block', 'type': 'paragraph',
             'paragraph': {'rich_text': [plain(p)]}} for p in body_paras]
    kids.append({'object': 'block', 'type': 'paragraph',
                 'paragraph': {'rich_text': [plain('详见：'), link('仓库文档', pairs[0][1])]}})
    r = api('PATCH', f'/blocks/{pid}/children', {'children': kids})
    if '__error__' in r:
        print('  FAIL body:', title, r['__error__'])
    else:
        print('  OK  ', title, '| links', len(pairs), '| paras', len(body_paras))

print('\nDONE')
