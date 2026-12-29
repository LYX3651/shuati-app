"""把常见格式的 PDF 题库转换成 bank.json（客观题）

用法:
    python pdf2bank.py <题库.pdf> [--title 题库名] [--out 输出目录] [--requires-calculation]

支持的常见排版（可混合）:
    一、单项选择题            -> 之后的题默认 single
    二、多项选择题            -> multiple
    三、判断题                -> judge
    第一章 xxx                -> chapter
    1. 题干……（  ）
    A. 选项  B. 选项          （同一行多个选项也能拆开）
    C. 选项  D. 选项
    答案：B   /  【答案】AC  /  正确答案：对
    解析：……                 （可选，可多行）

如果答案集中放在文末（如 "1-5 BACDA"、"1.B 2.C"），也会尝试自动匹配。
不同 PDF 排版差异较大，转换后会输出问题清单，需要时再针对性调整规则。
"""
import argparse
import json
import os
import re
import sys

try:
    import pymupdf as fitz
except ImportError:
    import fitz  # PyMuPDF

TYPE_HEADERS = [
    (re.compile(r"^[一二三四五六七八九十\d]+[、.．]\s*(单项?选择题?|单选题?)"), "single"),
    (re.compile(r"^[一二三四五六七八九十\d]+[、.．]\s*(多项?选择题?|多选题?|不定项选择题?)"), "multiple"),
    (re.compile(r"^[一二三四五六七八九十\d]+[、.．]\s*(判断题?|是非题?)"), "judge"),
]
CHAPTER_RE = re.compile(r"^(第[一二三四五六七八九十百\d]+[章节篇部分单元].*)$")
Q_RE = re.compile(r"^\s*(\d{1,4})\s*[.．、)）]\s*(.+)$")
OPT_SPLIT_RE = re.compile(r"(?:(?<=[\s）)])|^)([A-H])\s*[.．、:：)）]\s*")
ANS_RE = re.compile(r"^\s*[【\[]?\s*(?:正确)?答案\s*[】\]]?\s*[:：]?\s*(.+)$")
EXP_RE = re.compile(r"^\s*[【\[]?\s*(?:答案)?解析\s*[】\]]?\s*[:：]?\s*(.*)$")
KEY_RANGE_RE = re.compile(r"(\d+)\s*[-~—–]\s*(\d+)\s*[:：.]?\s*([A-H对错√×]+)")
KEY_SINGLE_RE = re.compile(r"(\d+)\s*[.．、:：]\s*([A-H]+|对|错|√|×|正确|错误)")


def extract_lines(pdf_path: str) -> list[str]:
    doc = fitz.open(pdf_path)
    lines = []
    for page in doc:
        text = page.get_text("text")
        for raw in text.splitlines():
            s = raw.replace("　", " ").strip()
            if not s or re.fullmatch(r"(第?\s*\d+\s*页.*|\d+\s*/\s*\d+|-\s*\d+\s*-)", s):
                continue
            lines.append(s)
    return lines


def normalize_judge(ans: str) -> str | None:
    a = ans.strip()
    if a[:2] in ("正确",) or a[:1] in ("对", "√", "是", "T", "A"):
        return "正确"
    if a[:2] in ("错误",) or a[:1] in ("错", "×", "否", "F", "B", "X"):
        return "错误"
    return None


def parse(lines: list[str]) -> tuple[list[dict], list[str]]:
    questions: list[dict] = []
    warnings: list[str] = []
    cur_type = None
    chapter = None
    q = None
    mode = None  # stem / options / explanation

    def flush():
        nonlocal q
        if q:
            q["stem"] = q["stem"].strip()
            if q.get("explanation"):
                q["explanation"] = q["explanation"].strip()
            questions.append(q)
        q = None

    for line in lines:
        matched_type = None
        for rx, t in TYPE_HEADERS:
            if rx.match(line):
                matched_type = t
        if matched_type:
            flush()
            cur_type = matched_type
            continue
        m = CHAPTER_RE.match(line)
        if m and len(line) < 40:
            flush()
            chapter = m.group(1).strip()
            continue

        m = ANS_RE.match(line)
        if m and q:
            q["answer_raw"] = m.group(1).strip()
            mode = "after_answer"
            continue
        m = EXP_RE.match(line)
        if m and q:
            q["explanation"] = m.group(1)
            mode = "explanation"
            continue

        m = Q_RE.match(line)
        if m and (q is None or mode in ("options", "after_answer", "explanation") or not q.get("options")):
            # 新题
            if q is None or mode != "stem" or q.get("options") or q.get("answer_raw"):
                flush()
                q = {"no": int(m.group(1)), "type": cur_type, "chapter": chapter,
                     "stem": m.group(2), "options": []}
                mode = "stem"
                # 题干同一行内带选项
                rest = q["stem"]
                parts = OPT_SPLIT_RE.split(rest)
                if len(parts) >= 5 and parts[1] == "A":
                    q["stem"] = parts[0]
                    for i in range(1, len(parts) - 1, 2):
                        q["options"].append(f"{parts[i]}. {parts[i + 1].strip()}")
                    mode = "options"
                continue

        if q is None:
            continue

        # 选项行
        parts = OPT_SPLIT_RE.split(line)
        if len(parts) >= 3 and parts[0].strip() == "" and mode != "explanation":
            for i in range(1, len(parts) - 1, 2):
                q["options"].append(f"{parts[i]}. {parts[i + 1].strip()}")
            mode = "options"
            continue

        if mode == "stem":
            q["stem"] += line
        elif mode == "options" and q["options"]:
            q["options"][-1] += line
        elif mode == "explanation":
            q["explanation"] = q.get("explanation", "") + "\n" + line
    flush()
    return questions, warnings


def apply_answer_key(questions: list[dict], lines: list[str]):
    """尝试从文末的集中答案中补全答案"""
    missing = [q for q in questions if not q.get("answer_raw")]
    if not missing:
        return
    key: dict[int, str] = {}
    tail = "\n".join(lines[-400:])
    for m in KEY_RANGE_RE.finditer(tail):
        a, b, letters = int(m.group(1)), int(m.group(2)), m.group(3)
        if b - a + 1 == len(letters):
            for i, ch in enumerate(letters):
                key[a + i] = ch
    for m in KEY_SINGLE_RE.finditer(tail):
        key.setdefault(int(m.group(1)), m.group(2))
    for q in missing:
        if q["no"] in key:
            q["answer_raw"] = key[q["no"]]


def finalize(questions: list[dict]) -> tuple[list[dict], list[str]]:
    out, problems = [], []
    seen_ids = set()
    for idx, q in enumerate(questions, 1):
        raw = (q.get("answer_raw") or "").strip()
        t = q.get("type")
        opts = q.get("options", [])
        if t is None:
            if not opts:
                t = "judge"
            else:
                letters = re.findall(r"[A-H]", raw.upper())
                t = "multiple" if len(letters) > 1 else "single"
        item = {"id": str(q["no"]), "type": t, "stem": q["stem"]}
        if item["id"] in seen_ids:
            item["id"] = f"{q['no']}_{idx}"
        seen_ids.add(item["id"])
        if q.get("chapter"):
            item["chapter"] = q["chapter"]
        if t == "judge":
            ans = normalize_judge(raw) if raw else None
            if ans is None:
                problems.append(f"题 {q['no']}：判断题答案无法识别「{raw}」")
                continue
            item["answer"] = ans
        else:
            letters = "".join(dict.fromkeys(re.findall(r"[A-H]", raw.upper())))
            if not letters:
                problems.append(f"题 {q['no']}：缺少答案")
                continue
            if len(opts) < 2:
                problems.append(f"题 {q['no']}：选项不足")
                continue
            if t == "single" and len(letters) > 1:
                t = item["type"] = "multiple"
            item["options"] = opts
            item["answer"] = letters
        if q.get("explanation"):
            item["explanation"] = q["explanation"]
        out.append(item)
    return out, problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pdf")
    ap.add_argument("--title")
    ap.add_argument("--requires-calculation", action="store_true", help="明确声明为计算题库，默认关闭")
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    title = args.title or os.path.splitext(os.path.basename(args.pdf))[0]
    out_dir = args.out or os.path.join(os.path.dirname(os.path.abspath(args.pdf)), "banks_out", title)
    os.makedirs(out_dir, exist_ok=True)

    lines = extract_lines(args.pdf)
    raw_qs, _ = parse(lines)
    apply_answer_key(raw_qs, lines)
    qs, problems = finalize(raw_qs)

    bank = {"id": re.sub(r"[\\/:*?\"<>|\s]+", "_", title), "title": title,
            "requiresCalculation": args.requires_calculation, "questions": qs}
    json_path = os.path.join(out_dir, "bank.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(bank, f, ensure_ascii=False, indent=1)

    print(f"识别到 {len(raw_qs)} 题，成功转换 {len(qs)} 题 -> {json_path}")
    if problems:
        print(f"{len(problems)} 题未能转换：")
        for p in problems[:40]:
            print("  -", p)

    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from pack_bank import pack
    pack(json_path, os.path.join(out_dir, f"{title}.zip"))


if __name__ == "__main__":
    main()
