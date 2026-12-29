import Foundation

/// Deliberately small grammar: never evaluate recognized text as code.
struct InkCalculation {
    let value: String
    let steps: [String]

    enum Problem: String, LocalizedError {
        case syntax = "请核对算式。变量、方程或上下分式可用「问 AI」处理。"
        case zero = "除数不能为零，请核对分母。"
        case domain = "结果超出实数或可计算范围。"
        case limit = "算式过长或嵌套过深，请分段圈选。"
        var errorDescription: String? { rawValue }
    }

    static func solve(_ source: String) throws -> InkCalculation {
        guard source.utf8.count <= 4096 else { throw Problem.limit }
        var s = source.folding(options: .widthInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasSuffix("=") { s.removeLast() }
        for (a, b) in [("−","-"), ("–","-"), ("×","*"), ("·","*"), ("÷","/"), ("∕","/"),
                       ("²","^2"), ("³","^3"), ("[","("), ("]",")"), ("pi","π")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        s = s.replacingOccurrences(of: #"(?<=[0-9)])\s*x\s*(?=[0-9(])"#, with: "*", options: .regularExpression)
        var parser = Parser(input: Array(s))
        let answer = try parser.expression(0, 0)
        guard parser.peek == nil else { throw Problem.syntax }
        return InkCalculation(value: format(answer), steps: parser.steps)
    }

    private static func format(_ x: Double) -> String {
        x == 0 ? "0" : String(format: "%.14g", locale: Locale(identifier: "en_US_POSIX"), x)
    }

    private struct Parser {
        let input: [Character]
        var i = 0
        var steps: [String] = []

        var peek: Character? {
            mutating get {
                while i < input.count, input[i].isWhitespace { i += 1 }
                return i < input.count ? input[i] : nil
            }
        }

        mutating func expression(_ minPower: Int, _ depth: Int) throws -> Double {
            guard depth < 48 else { throw Problem.limit }
            guard let head = peek else { throw Problem.syntax }
            var v: Double
            if head == "+" || head == "-" || head == "√" {
                i += 1
                let arg = try expression(head == "√" ? 5 : 3, depth + 1)
                if head == "√" {
                    v = sqrt(arg)
                    steps.append("√(\(format(arg))) = \(format(v))")
                } else { v = head == "-" ? -arg : arg }
            } else if head == "π" {
                i += 1
                v = Double.pi
            } else if head == "(" || head.isLetter {
                let start = i
                while i < input.count, input[i].isLetter { i += 1 }
                let fn = String(input[start..<i])
                guard peek == "(" else { throw Problem.syntax }
                i += 1
                let arg = try expression(0, depth + 1)
                guard peek == ")" else { throw Problem.syntax }
                i += 1
                switch fn {
                case "": v = arg
                case "sqrt": v = sqrt(arg)
                case "sin": v = sin(arg)
                case "cos": v = cos(arg)
                case "tan":
                    guard abs(cos(arg)) > 1e-14 else { throw Problem.domain }
                    v = tan(arg)
                case "abs": v = abs(arg)
                case "ln": v = log(arg)
                case "log": v = log10(arg)
                default: throw Problem.syntax
                }
                if !fn.isEmpty { steps.append("\(fn)(\(format(arg))) = \(format(v))") }
            } else {
                let start = i
                while i < input.count, input[i].isNumber || input[i] == "." { i += 1 }
                guard i > start, let n = Double(String(input[start..<i])) else { throw Problem.syntax }
                v = n
            }
            guard v.isFinite else { throw Problem.domain }
            while let token = peek {
                let power: Int
                switch token {
                case "+", "-": power = 1
                case "*", "/": power = 2
                case "^": power = 4
                case "%": power = 6
                default: return v
                }
                guard power >= minPower else { return v }
                i += 1
                if token == "%" { v /= 100; continue }
                let rhs = try expression(token == "^" ? power : power + 1, depth + 1)
                let left = v
                switch token {
                case "+": v += rhs
                case "-": v -= rhs
                case "*": v *= rhs
                case "/":
                    guard rhs != 0 else { throw Problem.zero }
                    v /= rhs
                default:
                    guard left != 0 || rhs > 0 else { throw Problem.domain }
                    v = pow(v, rhs)
                }
                guard v.isFinite else { throw Problem.domain }
                let symbol = token == "*" ? "×" : (token == "/" ? "÷" : String(token))
                steps.append("(\(format(left))) \(symbol) (\(format(rhs))) = \(format(v))")
            }
            return v
        }
    }
}
