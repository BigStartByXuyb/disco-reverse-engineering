import sys, re, json, subprocess, urllib.request, urllib.error
sys.stdout.reconfigure(encoding='utf-8')

ROOT = '4016f59e-c8ba-8159-bde0-eebbb26d4b36'


def get_token():
    out = subprocess.run(['ntn', 'auth', 'token'], capture_output=True, text=True,
                         shell=True, encoding='utf-8', errors='replace')
    raw = (out.stdout or '').strip().splitlines()[-1]
    m = re.search(r'(ntn_[A-Za-z0-9_\-]+|secret_[A-Za-z0-9_\-]+|[A-Za-z0-9_\-]{40,})', raw)
    return m.group(1) if m else raw


TOKEN = get_token()


def api(method, path, body=None, version='2022-06-28'):
    data = json.dumps(body).encode('utf-8') if body is not None else None
    req = urllib.request.Request('https://api.notion.com/v1' + path, data=data, method=method,
                                 headers={'Authorization': 'Bearer ' + TOKEN,
                                          'Notion-Version': version,
                                          'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read().decode('utf-8'))
    except urllib.error.HTTPError as e:
        raise RuntimeError(f'{method} {path} -> HTTP {e.code}: ' + e.read().decode('utf-8', 'replace')[:500])


def sel(name, opts):
    return {'name': name, 'select': {'options': [{'name': o} for o in opts]}}


props = {
    '标题': {'name': '标题', 'title': {}},
    '日期': {'name': '日期', 'date': {}},
    '状态': sel('状态', ['进行中', '已停', '已废弃', '已完成']),
    '方向': sel('方向', ['启动器', '界面配置', '逻辑层', '多语言', '配方', '文档', '协作']),
    '执行 agent': sel('执行 agent', ['Claude Code', 'Codex', 'Cursor', '人']),
    '停在哪': {'name': '停在哪', 'rich_text': {}},
    '为什么停': {'name': '为什么停', 'rich_text': {}},
    '重启入口': {'name': '重启入口', 'rich_text': {}},
    '前置条件': {'name': '前置条件', 'rich_text': {}},
    '关联文件': {'name': '关联文件', 'rich_text': {}},
    '置信度': sel('置信度', ['取证', '强旁证', '推断', '未取证']),
    'Agent status': {'name': 'Agent status', 'rich_text': {}},
    'Agent blocked': {'name': 'Agent blocked', 'checkbox': {}},
}

body = {
    'parent': {'type': 'page_id', 'page_id': ROOT},
    'title': [{'type': 'text', 'text': {'content': '施工日志（看板）'}}],
    'properties': props,
}

db = api('POST', '/databases', body)
DB_ID = db['id']
print('created database:', DB_ID)
print('url:', db.get('url'))


def txt(s):
    return {'rich_text': [{'type': 'text', 'text': {'content': s[:1900]}}]}


def row(title, date, status, direction, where, why, reentry, pre, files, conf, agent_status):
    return {
        'parent': {'database_id': DB_ID},
        'properties': {
            '标题': {'title': [{'type': 'text', 'text': {'content': title}}]},
            '日期': {'date': {'start': date}},
            '状态': {'select': {'name': status}},
            '方向': {'select': {'name': direction}},
            '停在哪': txt(where),
            '为什么停': txt(why),
            '重启入口': txt(reentry),
            '前置条件': txt(pre),
            '关联文件': txt(files),
            '置信度': {'select': {'name': conf}},
            'Agent status': txt(agent_status),
            'Agent blocked': {'checkbox': False},
        },
    }


ROWS = [
    row('2026-10-16 离线版跑通（事件桩）',
        '2026-10-16', '已完成', '启动器',
        '已跑通，中文主菜单可进',
        '目标达成（看界面）',
        'docs/JOURNAL/2026-10-16-离线版跑通.md',
        'C:\\Disco 已部署；x86 ACE 缺失（走事件桩）',
        'tools/offline-launcher/ ｜ C:\\Disco\\6000\\cver\\360\\sdf\\STARTUP_OFFLINE_TEST.SDF',
        '取证', ''),

    row('2026-10-21~22 架构与 DMB 取证',
        '2026-10-22', '已停', '逻辑层',
        'DMB 反编译十字路口：已判定小端 SH3，但未继续反汇编',
        '没有 SH 板卡 → 反编译出来也无法验证；且不影响「能打开」这个目标',
        '从 dsbin\\LightDrv.DMB（42 KB）开始；Ghidra 有 SuperH 模块',
        '需 SH3 反汇编器；接受「只能读不能跑」',
        'docs/SDF-ARCHITECTURE.md ｜ docs/CONFIG-VS-CODE.md ｜ docs/JOURNAL/2026-10-21-架构与DMB取证.md',
        '取证', ''),

    row('多语言 5 段结构 + 4 种编码',
        '2026-10-22', '已完成', '多语言',
        '机制已取证：5 段 + COMMON；每段各自编码',
        '—',
        'docs/SDF-ARCHITECTURE.md §5',
        '改 .sdf 必须字节级替换，禁止另存 UTF-8',
        'docs/sdf-lang-geom-diff.csv（85 文件 / 562 行差异）',
        '取证', ''),

    row('配置层 vs 业务层边界',
        '2026-10-22', '已完成', '逻辑层',
        '已取证：配置只有 46 个动词，无算术/循环',
        '—',
        'docs/CONFIG-VS-CODE.md',
        '—',
        'CMN.dll 导出表 328 个；131 模块 / 755 种命令',
        '取证', ''),

    row('Notion 三通道 + 施工日志体系',
        '2026-10-22', '已完成', '协作',
        '已打通：Claude Code plugin / ntn CLI / Codex MCP',
        '—',
        'docs/NOTION-SETUP.md §8',
        'Codex 侧必须写三份 config（启动器会覆盖 config.toml）',
        'docs/NOTION-SETUP.md ｜ skills/notion-journal/SKILL.md',
        '取证', ''),

    row('挖 .DFD 配方语义 + .ddf 变量注释',
        '2026-10-23', '进行中', '配方',
        '未开始（下一步）',
        '—',
        'C:\\Disco\\6000\\cver\\360\\dev\\*.DFD ｜ ddf\\*.ddf（三语注释）',
        '—',
        '—',
        '未取证', ''),
]

for r in ROWS:
    try:
        p = api('POST', '/pages', r)
        t = r['properties']['标题']['title'][0]['text']['content']
        print('  row OK:', t)
    except Exception as e:
        print('  row FAIL:', r['properties']['标题']['title'][0]['text']['content'], e)

print('\nDONE  db=', DB_ID)
