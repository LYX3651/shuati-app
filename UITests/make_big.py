"""生成与真实备份规模相近的假数据：4 个题库 2679 题、661 条记录、12 张图片"""
import json, os, random, sys, zipfile
random.seed(1)
T = lambda n: "".join(random.choice("的一是在不了有和人这中大为上个国我以要他时来用们") for _ in range(n))
now = 1797350164977
z = zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED)
banks, recs, wrong = [("env", 50), ("xi", 1098), ("ai", 763), ("sec", 768)], {}, {}
for n, (bid, cnt) in enumerate(banks, 1):
    qs = []
    for i in range(1, cnt + 1):
        q = {"id": str(i), "type": "single", "stem": T(40), "options": [{"key": k, "text": T(15)} for k in "ABCD"],
             "answer": ["B"], "explanation": T(80), "chapter": f"第{i // 50 + 1}章"}
        if bid == "ai" and i <= 12:
            q["image"] = f"images/{i}.png"
            z.writestr(f"banks/{n:04d}/images/{i}.png", os.urandom(100_000))
        if bid == "sec" and i <= 661:
            recs[f"sec::{i}"] = {"selected": ["A"], "correct": i > 207, "date": now - i * 1000, "attempts": 1, "correctCount": int(i > 207)}
            if i <= 207:
                wrong[f"sec::{i}"] = {"wrongCount": 1, "streak": 0, "lastWrong": now - i, "lastSelected": ["A"]}
        qs.append(q)
    z.writestr(f"banks/{n:04d}/bank.json", json.dumps({"id": bid, "title": f"题库{n}", "subtitle": "假数据", "importedAt": now, "questions": qs}, ensure_ascii=False))
z.writestr("backup.json", json.dumps({"format": "shuati-backup", "version": 1, "appVersion": "0.3.0", "platform": "ios-lite", "createdAt": now, "bankCount": 4, "questionCount": 2679, "examCount": 0}))
z.writestr("settings.json", json.dumps({"aiKey": "fake", "aiModel": "m", "aiBaseURL": "https://example.com", "searchKeys": {"bocha": ""}, "searchEngine": "bocha", "aiTemperature": 0.7}))
z.writestr("userdata.json", json.dumps({"records": recs, "wrong": wrong, "favorites": {"sec::1": now}, "aiCache": {"sec::1": T(3000)}, "sequence": {"sec": 655}, "daily": {"2026-12-14": 189}, "dailyCorrect": {"2026-12-14": 120}}, ensure_ascii=False))
z.writestr("exams.json", "[]")
z.close()
