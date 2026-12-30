// Run with node tools/tests/formula_layout.js from the project root.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const engine = vm.createContext({});
for (const name of ["web/katex/katex.min.js", "web/formula-layout.js"]) {
    vm.runInContext(fs.readFileSync(name, "utf8"), engine);
}
const spans = text => JSON.parse(engine.formulaSpans(text));
const stack = s => spans(s).map(x => x.stack).join("");
for (const [input, expected] of [
    ["1/2", "\\(\\frac{1}{2}\\)"],
    ["x^12", "\\(x^{12}\\)"],
    ["x₁+x₂=3", "\\(x_{1}+x_{2}=3\\)"],
    ["(x+1)/(x-1)", "\\(\\frac{(x+1)}{(x-1)}\\)"],
    ["√(a²+b²)", "\\(\\sqrt{a^{2}+b^{2}}\\)"],
    ["sqrt(x)", "\\(\\sqrt{x}\\)"],
    ["\\frac{1}{3}", "\\(\\frac{1}{3}\\)"],
    ["a/b^2", "\\(a/b^{2}\\)"],
    ["通分得 1/2+1/3=5/6。", "\\(\\frac{1}{2}+\\frac{1}{3}=\\frac{5}{6}\\)"],
    ["a/b/c+1/4", "\\(a/b/c+\\frac{1}{4}\\)"],
    ["a/b/c", "\\(a/b/c\\)"],
    ["$1/2$", "$\\frac{1}{2}$"]
]) assert.equal(stack(input), expected, input);

for (const s of ["这是普通题目", "____", "2026/12/30", "https://example.org/a/b", "$5 和 $10",
    "x^(", "$x^2$", "$$x^{2}$$", "\\(\\frac{2}{3}\\)", "\\[x+1\\]", "\x60x^2\x60",
    "√x²", "\\href{javascript:foo}{a}", "\\def\\x{x}", "x^2%"]) {
    assert.deepEqual(spans(s), [], s);
}
const mixed = "📚若 x²+1=3，则 x=____，原有 $a^{2}$ 保留。";
let result = mixed;
for (const hit of spans(mixed).reverse()) {
    assert.equal(mixed.slice(hit.start, hit.start + hit.raw.length), hit.raw);
    result = result.slice(0, hit.start) + hit.stack + result.slice(hit.start + hit.raw.length);
}
assert.equal(result, "📚若 \\(x^{2}+1=3\\)，则 \\(x=\\)____，原有 $a^{2}$ 保留。");
assert.deepEqual(spans(result), []);
const bank = JSON.parse(fs.readFileSync("examples/formula_cleanup.json", "utf8"));
assert.deepEqual(bank.questions.map(q => spans(q.stem).length), [2,1,3,3,1,0]);
assert.deepEqual(bank.questions.map(q => spans(q.explanation || "").length), [2,1,0,0,0,0]);
assert.deepEqual(spans("由 x²=4，得 x=±2。").map(hit => hit.raw), ["x²=4", "x=±2"]);
assert.ok(stack("∫_0^1 x² dx").includes("\\int"));
assert.ok(!stack("lim_{x→0} sin(x)/x").includes("\\sin \\frac"));
console.log("Formula layout checks passed: inline/stacked math, protected text, UTF-16 ranges and example bank.");
