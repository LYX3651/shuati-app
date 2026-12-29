"""校验 bank.json 并打包成可一键导入的 zip

用法:
    python pack_bank.py <bank.json> [输出.zip]

bank.json 同目录下的 images/ 文件夹会一并打包。
"""
import json
import os
import re
import sys
import zipfile

VALID_TYPES = {"single", "multiple", "judge", "fill", "essay"}


def validate(bank: dict) -> list[str]:
    problems = []
    if "requiresCalculation" in bank and not isinstance(bank["requiresCalculation"], bool):
        problems.append("题库 requiresCalculation 必须是布尔值 true 或 false，其他值不会开启演算")
    qs = bank.get("questions", [])
    if not qs:
        problems.append("没有题目")
    seen = set()
    for i, q in enumerate(qs, 1):
        tag = f"第{i}题(id={q.get('id')})"
        if "requiresCalculation" in q:
            problems.append(f"{tag} requiresCalculation 只能放在题库根对象，与 questions 同级")
        qid = str(q.get("id", i))
        if qid in seen:
            problems.append(f"{tag} id 重复")
        seen.add(qid)
        t = q.get("type")
        if t not in VALID_TYPES:
            problems.append(f"{tag} 题型无效: {t}")
        if not str(q.get("stem", "")).strip():
            problems.append(f"{tag} 题干为空")
        ans = q.get("answer")
        if ans in (None, "", []):
            problems.append(f"{tag} 缺少答案")
        if t in ("single", "multiple"):
            opts = q.get("options") or []
            if len(opts) < 2:
                problems.append(f"{tag} 选项少于 2 个")
            letters = "".join(ans) if isinstance(ans, list) else str(ans)
            keys = set()
            for j, o in enumerate(opts):
                if isinstance(o, dict):
                    keys.add(str(o.get("key", chr(65 + j))).upper())
                else:
                    s = str(o).strip()
                    keys.add(s[0].upper() if len(s) > 1 and s[1] in ".．、:：)） " else chr(65 + j))
            for ch in letters.upper():
                if ch.isalpha() and ch not in keys:
                    problems.append(f"{tag} 答案 {ch} 不在选项中")
            if t == "single" and len([c for c in letters if c.isalpha()]) != 1:
                problems.append(f"{tag} 单选题答案数量不是 1: {letters}")
        if t in ("fill", "essay") and q.get("options"):
            problems.append(f"{tag} 填空题 / 简答题不应有选项")
        if t == "fill":
            blanks = len(re.findall(r"_{2,}", str(q.get("stem", ""))))
            n = len(ans) if isinstance(ans, list) else 1
            if blanks == 0:
                problems.append(f"{tag} 填空题题干中没有 ____")
            elif n != blanks:
                problems.append(f"{tag} 有 {blanks} 个空，但答案有 {n} 个")
    return problems


def pack(json_path: str, out_path: str | None = None) -> str:
    with open(json_path, encoding="utf-8") as f:
        bank = json.load(f)
    problems = validate(bank)
    base_dir = os.path.dirname(os.path.abspath(json_path))
    for q in bank.get("questions", []):
        img = q.get("image")
        if img and not os.path.exists(os.path.join(base_dir, img)):
            problems.append(f"题目 {q.get('id')} 的图片不存在: {img}")
    if problems:
        print(f"发现 {len(problems)} 个问题:")
        for p in problems[:50]:
            print("  -", p)
        if len(problems) > 50:
            print(f"  ... 另有 {len(problems) - 50} 个")
    if out_path is None:
        title = bank.get("title") or os.path.splitext(os.path.basename(json_path))[0]
        out_path = os.path.join(base_dir, f"{title}.zip")
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("bank.json", json.dumps(bank, ensure_ascii=False, indent=1))
        img_dir = os.path.join(base_dir, "images")
        if os.path.isdir(img_dir):
            for root, _, files in os.walk(img_dir):
                for fn in files:
                    full = os.path.join(root, fn)
                    z.write(full, os.path.relpath(full, base_dir).replace(os.sep, "/"))
    counts = {}
    for q in bank.get("questions", []):
        counts[q.get("type")] = counts.get(q.get("type"), 0) + 1
    print(f"已生成 {out_path}：共 {len(bank.get('questions', []))} 题 {counts}")
    return out_path


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    pack(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
