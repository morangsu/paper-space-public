#!/usr/bin/env python3
"""一次性修复：把历史上重名的卡片模板改成唯一名，**并同步卡片快照里的名字**。

## 为什么必须同步快照

模板没有稳定标识，卡片（notes.fields_json 的 `_template`）里存的是
**模板快照**，而 `countCardsUsingTemplate` 靠快照里的 `name` 回指模板。
只改模板名不改快照，那些卡就「找不到所属模板」——
用量统计会错、删除前的占用检查会放行，等于把数据保护拆掉。

## 怎么确定一张卡属于哪个模板

**不能只按名字匹配**：重名时两个模板名字一样，分不清。
按**字段 key 集合**（排序后比较）匹配才准——同一模板的字段 key 是稳定的
（v3.6 起 key 在建模时就定下，拖拽重排也不换）。

若字段 key 也对不上（历史脏数据），退化为名字匹配，并**如实报告**。

## 用法
    python fix_template_dupes.py <sqlite>            # 只报告
    python fix_template_dupes.py <sqlite> --apply    # 实际写入
"""
import json
import sqlite3
import sys

KEY = 'card_templates_json'
BUILTIN = {'正反面', '填空', '选择'}
TEMPLATE_SNAPSHOT_KEY = '_template'


def field_keys(tpl: dict) -> tuple:
    return tuple(sorted(f.get('key', '') for f in tpl.get('fields', [])))


def main() -> int:
    if len(sys.argv) < 2:
        print('用法: fix_template_dupes.py <sqlite> [--apply]')
        return 2
    path = sys.argv[1]
    apply = '--apply' in sys.argv[2:]

    con = sqlite3.connect(path)
    row = con.execute(
        'SELECT value FROM app_settings WHERE key = ?', (KEY,)
    ).fetchone()
    if not row:
        print('库里没有自定义模板，无需修复')
        return 0

    templates = json.loads(row[0])
    print(f'自定义模板 {len(templates)} 个')

    # ── 1) 给每个模板定唯一名，记下「旧名 -> 新名」按字段 key 归属 ──
    used = set(BUILTIN)
    renames = []  # (index, old_name, new_name, field_keys)
    for i, t in enumerate(templates):
        original = (t.get('name') or '').strip() or '未命名模板'
        name = original
        n = 2
        while name in used:
            name = f'{original} {n}'
            n += 1
        used.add(name)
        if name != t.get('name'):
            print(f'  [{i + 1}] {t.get("name")!r} -> {name!r}')
            renames.append((i, t.get('name'), name, field_keys(t)))
            t['name'] = name
        else:
            print(f'  [{i + 1}] {t.get("name")!r} 保持不变')

    if not renames:
        print('没有重名，无需改动')
        return 0

    # ── 2) 同步卡片快照 ──
    # 按字段 key 集合建立「新名字」索引；同 key 集合只可能有一个改过名的模板
    by_keys = {rk: new for (_i, _o, new, rk) in renames}
    notes = con.execute(
        "SELECT id, fields_json FROM notes "
        "WHERE model_type = 'custom' AND deleted_at IS NULL"
    ).fetchall()

    updated = 0
    unmatched = []
    for nid, raw in notes:
        try:
            data = json.loads(raw)
        except (TypeError, ValueError):
            continue
        snap = data.get(TEMPLATE_SNAPSHOT_KEY)
        if not isinstance(snap, dict):
            continue
        old_name = snap.get('name')
        snap_keys = tuple(sorted(f.get('key', '') for f in snap.get('fields', [])))

        new_name = by_keys.get(snap_keys)
        if new_name is None:
            if old_name in {o for (_i, o, _n, _k) in renames}:
                # 名字对得上但字段对不上：历史脏数据，不能瞎改。
                unmatched.append((nid, old_name, snap_keys))
            continue
        if old_name == new_name:
            continue
        snap['name'] = new_name
        data[TEMPLATE_SNAPSHOT_KEY] = snap
        con.execute(
            'UPDATE notes SET fields_json = ? WHERE id = ?',
            (json.dumps(data, ensure_ascii=False), nid),
        )
        updated += 1
        print(f'  note {nid}: 快照 {old_name!r} -> {new_name!r}')

    if unmatched:
        print('\n⚠️ 以下卡片名字对得上但字段 key 不匹配，未改动，需人工确认：')
        for nid, old_name, keys in unmatched:
            print(f'  note {nid}: name={old_name!r} keys={list(keys)}')

    if not apply:
        print(f'\n[dry-run] 将改模板名 {len(renames)} 个、卡片快照 {updated} 张；'
              f'加 --apply 才会写入')
        return 0

    con.execute(
        'INSERT INTO app_settings(key, value) VALUES(?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        (KEY, json.dumps(templates, ensure_ascii=False)),
    )
    con.commit()
    print(f'\n已写入：改模板名 {len(renames)} 个、卡片快照 {updated} 张')
    return 0


if __name__ == '__main__':
    sys.exit(main())
