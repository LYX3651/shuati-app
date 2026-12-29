"""Run from the repository root: python -m unittest discover -s tools/tests -v."""
import json
import re
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from tools.pack_bank import VALID_TYPES, pack, validate


ROOT = Path(__file__).resolve().parents[2]
EXAMPLE = ROOT / "examples" / "bank.json"


class BankExamples(unittest.TestCase):
    def setUp(self):
        self.bank = json.loads(EXAMPLE.read_text(encoding="utf-8"))

    def test_import_example_covers_all_question_types(self):
        self.assertEqual(validate(self.bank), [])
        self.assertEqual({q["type"] for q in self.bank["questions"]}, VALID_TYPES)

    def test_calculation_flag_is_optional_and_bank_scoped(self):
        self.assertIs(self.bank.pop("requiresCalculation"), False)
        self.assertEqual(validate(self.bank), [])
        for flag in (True, False):
            self.assertEqual(validate(dict(self.bank, requiresCalculation=flag)), [])
        for flag in (0, 1, "true", "false", None, {}):
            with self.subTest(flag=flag):
                issues = validate(dict(self.bank, requiresCalculation=flag))
                self.assertTrue(any("requiresCalculation" in issue for issue in issues))
        self.bank["questions"][0]["requiresCalculation"] = True
        self.assertTrue(any("题库根对象" in issue for issue in validate(self.bank)))

    def test_calculation_example_round_trip(self):
        source = EXAMPLE.with_name("calculation.json")
        bank = json.loads(source.read_text(encoding="utf-8"))
        self.assertEqual(validate(bank), [])
        self.assertIs(bank["requiresCalculation"], True)
        with tempfile.TemporaryDirectory() as folder:
            with ZipFile(pack(str(source), str(Path(folder) / "math.zip"))) as archive:
                self.assertEqual(json.loads(archive.read("bank.json")), bank)

    def test_formula_cleanup_example(self):
        bank = json.loads(EXAMPLE.with_name("formula_cleanup.json").read_text(encoding="utf-8"))
        self.assertEqual(validate(bank), [])
        self.assertIs(bank["requiresCalculation"], True)
        self.assertEqual(len(bank["questions"]), 6)
        self.assertEqual(len({q["id"] for q in bank["questions"]}), 6)

    def test_readme_snippets_are_real_banks(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        snippets = re.findall(r"```json\n(.*?)\n```", readme, re.DOTALL)
        self.assertTrue(snippets)
        for snippet in snippets:
            self.assertEqual(validate(json.loads(snippet)), [])

    def test_mixed_bank_round_trip_does_not_include_settings(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            (base / "images").mkdir()
            (base / "images" / "月球.png").write_bytes(b"test image")
            (base / "settings.json").write_text("{}", encoding="utf-8")
            self.bank["questions"][0]["image"] = "images/月球.png"
            source = base / "bank.json"
            source.write_text(json.dumps(self.bank), encoding="utf-8")
            out = pack(str(source), str(base / "test.zip"))
            with ZipFile(out) as archive:
                self.assertIsNone(archive.testzip())
                self.assertEqual(set(archive.namelist()), {"bank.json", "images/月球.png"})
                self.assertEqual(json.loads(archive.read("bank.json")), self.bank)

    def test_invalid_ids_answers_and_blanks_are_reported(self):
        questions = self.bank["questions"]
        questions[1]["id"] = questions[0]["id"]
        next(q for q in questions if q["type"] == "single")["answer"] = "Z"
        next(q for q in questions if q["type"] == "fill")["answer"] = ["只有一个"]
        problems = "\n".join(validate(self.bank))
        for message in ("id 重复", "不在选项中", "个空"):
            self.assertIn(message, problems)


class Distribution(unittest.TestCase):
    def test_bundled_license_matches_repository(self):
        self.assertEqual(
            (ROOT / "LICENSE").read_text(encoding="utf-8"),
            (ROOT / "web/licenses/GPL-3.0.txt").read_text(encoding="utf-8"),
        )

    def test_fonts_and_attributions(self):
        fonts = ROOT / "web/katex/fonts"
        license_text = (fonts / "OFL.txt").read_text(encoding="utf-8")
        self.assertIn("SIL OPEN FONT LICENSE", license_text)
        self.assertTrue(list(fonts.glob("*.woff2")))
        for font in fonts.glob("*.woff2"):
            self.assertIn(font.stem.split("-")[0], license_text)
