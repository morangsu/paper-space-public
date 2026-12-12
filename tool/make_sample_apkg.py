"""生成一份真实 Anki 导出格式（schema 11，collection.anki2）的 .apkg 样例。

不是给解析器用的假数据：zip 内是标准 collection.anki2（SQLite，ver=11，col.models JSON），
含 1 张正反面 + 1 张填空（cloze），另有 media 索引。
用法：python tool/make_sample_apkg.py [输出路径]
"""
import json
import os
import sqlite3
import sys
import tempfile
import time
import zipfile

TABLES = [
    """CREATE TABLE col (id integer primary key, crt integer, mod integer, scm integer,
        ver integer, dty integer, usn integer, ls integer, conf text, models text,
        decks text, dconf text, tags text)""",
    """CREATE TABLE notes (id integer primary key, guid text, mid integer, mod integer,
        usn integer, tags text, flds text, sfld text, csum integer, flags integer, data text)""",
    """CREATE TABLE cards (id integer primary key, nid integer, did integer, ord integer,
        mod integer, usn integer, type integer, queue integer, due integer, ivl integer,
        factor integer, reps integer, lapses integer, left integer, odue integer,
        odid integer, flags integer, data text)""",
    """CREATE TABLE revlog (id integer primary key, cid integer, usn integer, ease integer,
        ivl integer, lastIvl integer, factor integer, time integer, type integer)""",
    """CREATE TABLE graves (usn integer, oid integer, type integer)""",
]

MODELS = {
    "1": {
        "id": 1, "name": "基础", "type": 0, "mod": 1700000000, "usn": -1, "sortf": 0, "did": 1,
        "flds": [
            {"name": "正面", "ord": 0, "sticky": False, "rtl": False, "font": "Arial", "size": 20},
            {"name": "背面", "ord": 1, "sticky": False, "rtl": False, "font": "Arial", "size": 20},
        ],
        "tmpls": [{"name": "卡片 1", "ord": 0, "qfmt": "{{正面}}",
                   "afmt": "{{FrontSide}}<hr id=answer>{{背面}}"}],
        "css": ".card { font-family: arial; font-size: 20px; }",
    },
    "2": {
        "id": 2, "name": "填空", "type": 1, "mod": 1700000000, "usn": -1, "sortf": 0, "did": 1,
        "flds": [{"name": "文本", "ord": 0, "sticky": False, "rtl": False, "font": "Arial", "size": 20}],
        "tmpls": [{"name": "填空题", "ord": 0, "qfmt": "{{文本}}", "afmt": "{{文本}}"}],
        "css": ".card { font-family: arial; font-size: 20px; }",
    },
}

DECKS = {"1": {"id": 1, "name": "默认", "conf": 1, "desc": "", "dyn": 0, "collapsed": False,
               "usn": -1, "newToday": [0, 0], "revToday": [0, 0], "lrnToday": [0, 0],
               "timeToday": [0, 0], "mod": 1700000000}}

NOTES = [
    (1001, "sample-basic-1", 1, "问：水的化学式是什么？\x1f答：H₂O", " 化学 "),
    (1002, "sample-cloze-1", 2, "{{c1::东京}}是日本的首都，最高峰是{{c2::富士山}}。", " 地理 "),
]


def build(path):
    now = int(time.time())
    tmp = tempfile.mkdtemp()
    db = os.path.join(tmp, "collection.anki2")
    con = sqlite3.connect(db)
    for ddl in TABLES:
        con.execute(ddl)

    con.execute(
        "INSERT INTO col (id, crt, mod, scm, ver, dty, usn, ls, conf, models, decks, dconf, tags)"
        " VALUES (?,?,?,?,11,0,0,0,?,?,?,?,?)",
        (1, now, now * 1000, now * 1000, "{}", json.dumps(MODELS, ensure_ascii=False),
         json.dumps(DECKS), "{}", "{}"),
    )

    for i, (nid, guid, mid, flds, tags) in enumerate(NOTES):
        con.execute(
            "INSERT INTO notes (id, guid, mid, mod, usn, tags, flds, sfld, csum, flags, data)"
            " VALUES (?,?,?,?,-1,?,?,0,0,0,'')",
            (nid, guid, mid, now, tags, flds),
        )
        con.execute(
            "INSERT INTO cards (id, nid, did, ord, mod, usn, type, queue, due, ivl, factor,"
            " reps, lapses, left, odue, odid, flags, data)"
            " VALUES (?,?,1,0,?,-1,0,0,?,2500,0,0,0,0,0,0,0,'')",
            (nid + 5000, nid, now, (i + 1) * 10),
        )

    con.commit()
    con.close()

    media = os.path.join(tmp, "media")
    with open(media, "w", encoding="utf-8") as f:
        json.dump({}, f)

    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.write(db, "collection.anki2")
        zf.write(media, "media")
    print(f"{path}  {os.path.getsize(path)}B")


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else "sample.apkg")
