import sys, json, re, subprocess, urllib.request, urllib.error
sys.stdout.reconfigure(encoding='utf-8')

ROOT = '4016f59e-c8ba-8159-bde0-eebbb26d4b36'

SUBS = [
    ('01', '快速接手（AGENTS）',        '4016f59e-c8ba-8175-a3e1-fbfde5bb2f42'),
    ('02', '施工日志索引',              '4016f59e-c8ba-81b6-b681-ef53ebba5e86'),
    ('03', '平台与架构（SDF / Decos）', '4016f59e-c8ba-814f-95e2-c59bf7f66485'),
    ('04', '配置层 vs 业务层',          '4016f59e-c8ba-812b-a555-f14ff4515f01'),
    ('05', 'Notion 与 Agent 协作',      '4016f59e-c8ba-817f-bf2a-fd3715a2fc52'),
    ('06', '施工记录 2026-10-16',       '4016f59e-c8ba-81ef-a311-eff133e1b6da'),
    ('07', '施工记录 2026-10-21~22',    '4016f59e-c8ba-81d9-a386-c3f9cb885b14'),
    ('08', '施工日志模板',              '4016f59e-c8ba-810f-923a-f5e5cbb3754f'),
]


def url(pid):
    return 'https://app.notion.com/p/' + pid.replace('-', '')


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


def t(s, bold=False, link=None):
    x = {'type': 'text', 'annotations': {'bold': bold}, 'text': {'content': s}}
    if link:
        x['text']['link'] = {'url': link}
    return x


def li(topic, where, pid):
    return {'object': 'block', 'type': 'bulleted_list_item',
            'bulleted_list_item': {'rich_text': [
                t(topic), t(' — '), t(where, True, url(pid))]}}


AV = SUBS[2][2]
CF = SUBS[3][2]
ID = SUBS[1][2]
LOG = SUBS[6][2]

blocks = [
    {'object': 'block', 'type': 'heading_2',
     'heading_2': {'rich_text': [t('📚 内容导航')]}},
    li('组态平台判定（是否商用组态软件）', '03 §1.3 ／ 04 §9', AV),
    li('绝对坐标模型与三条算术反证', '03 §4', AV),
    li('多语言存储结构（5 段）与编码约束（4 种）', '03 §5', AV),
    li('逻辑层载体（原生 DLL ／ DMB ／ SH3 机器码）', '03 §7', AV),
    li('配置层能力边界（46 个动词，无算术与循环）', '04 §0–§6', CF),
    li('与 MasterGo 流水线 B 的对照', '04 §8', CF),
    li('启动、直达指定界面、按按钮反查代码', '02 §二 操作口径', ID),
    li('终止点登记（已停方向与重启入口）', '02 §三', ID),
    li('取证过程与关键发现', '07 施工记录', LOG),
    {'object': 'block', 'type': 'divider', 'divider': {}},
    {'object': 'block', 'type': 'paragraph',
     'paragraph': {'rich_text': [t('全部子页')]}},
]

for num, name, pid in SUBS:
    blocks.append({'object': 'block', 'type': 'bulleted_list_item',
                   'bulleted_list_item': {'rich_text': [t(f'{num} · {name}', False, url(pid))]}})

r = api('GET', f'/blocks/{ROOT}/children?page_size=100')
anchor = None
for b in r.get('results', []):
    if b['type'] == 'callout':
        anchor = b['id']

body = {'children': blocks}
if anchor:
    body['after'] = anchor

res = api('PATCH', f'/blocks/{ROOT}/children', body)
print('FAIL: ' + res['__error__'] if '__error__' in res else
      f"OK  inserted {len(res.get('results', []))} blocks")
