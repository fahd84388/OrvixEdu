import Foundation
import Combine

/// Full CASIO fx-991EX ClassWiz expression evaluator (DEG/RAD, SHIFT, S<=>D fraction, Memory, Ans, Trig, Log/Ln, Roots, Factorial).
@MainActor
final class CalculatorEngine: ObservableObject {
    @Published var expression: String = ""
    @Published var resultText: String = "0"
    @Published var isShift: Bool = false
    @Published var isDeg: Bool = true
    @Published var memory: Double = 0
    @Published var lastAns: Double = 0

    private var lastCalculatedValue: Double?
    private var showingFraction: Bool = false

    func press(_ token: String) {
        HapticService.impact(.light)
        if isShift && token == "-" {
            expression += "/100"
            isShift = false
            return
        }
        expression += token
        isShift = false
    }

    func pressSci(_ fn: String) {
        HapticService.impact(.light)
        let s = isShift
        isShift = false
        switch fn {
        case "inv": expression += s ? "fact(" : "^(-1)"
        case "sqrt": expression += s ? "cbrt(" : "sqrt("
        case "sq": expression += s ? "^3" : "^2"
        case "pow": expression += s ? "^(1/" : "^("
        case "log": expression += s ? "10^(" : "log("
        case "ln": expression += s ? "e^(" : "ln("
        case "sin": expression += s ? "asin(" : "sin("
        case "cos": expression += s ? "acos(" : "cos("
        case "tan": expression += s ? "atan(" : "tan("
        case "pi": expression += s ? "e" : "π"
        default: break
        }
    }

    func toggleShift() {
        HapticService.selection()
        isShift.toggle()
    }

    func toggleDeg() {
        HapticService.selection()
        isDeg.toggle()
    }

    func memPlus() {
        HapticService.impact(.light)
        if isShift {
            expression += formatNumber(memory)
            isShift = false
            return
        }
        if let val = lastCalculatedValue, val.isFinite {
            memory += val
        }
    }

    func backspace() {
        HapticService.impact(.light)
        if !expression.isEmpty { expression.removeLast() }
    }

    func clear() {
        HapticService.impact(.medium)
        expression = ""
        resultText = "0"
        lastCalculatedValue = nil
        showingFraction = false
        isShift = false
    }

    func toggleSD() {
        guard let val = lastCalculatedValue else { return }
        HapticService.selection()
        showingFraction.toggle()
        resultText = showingFraction ? toFraction(val) : formatNumber(val)
    }

    func calculate() {
        guard !expression.isEmpty else { return }
        HapticService.impact(.medium)
        do {
            let value = try evaluateExpression(expression)
            guard value.isFinite else { throw CalcError.math }
            let rounded = (value * 1e12).rounded() / 1e12
            lastAns = rounded
            lastCalculatedValue = rounded
            showingFraction = false
            resultText = formatNumber(rounded)
        } catch {
            resultText = "Syntax/Math ERR"
        }
    }

    func evaluateExpression(_ raw: String) throws -> Double {
        let tokens = try tokenize(raw)
        var parser = Parser(tokens: tokens, isDeg: isDeg, ans: lastAns)
        let val = try parser.parseExpression()
        if parser.hasRemaining { throw CalcError.syntax }
        return val
    }

    private func formatNumber(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1e15 {
            return String(format: "%.0f", v)
        }
        return String(v)
    }

    private func toFraction(_ val: Double) -> String {
        guard val.isFinite, abs(val) <= 1e7 else { return formatNumber(val) }
        let sign = val < 0 ? "-" : ""
        let x = abs(val)
        var bestN = 1, bestD = 1, bestErr = abs(x - 1)
        for d in 1...500 {
            let n = Int((x * Double(d)).rounded())
            let err = abs(x - Double(n) / Double(d))
            if err < bestErr { bestErr = err; bestN = n; bestD = d }
            if err < 1e-9 { break }
        }
        if bestErr > 1e-6 || bestD == 1 { return formatNumber(val) }
        return "\(sign)\(bestN)⁄\(bestD)"
    }

    // MARK: - Tokenizer & Recursive-Descent Math Parser
    enum CalcError: Error { case syntax, math }

    enum Token: Equatable {
        case number(Double)
        case ident(String)
        case op(Character)
        case lparen, rparen
    }

    private func tokenize(_ raw: String) throws -> [Token] {
        let s = raw.replacingOccurrences(of: "×10^", with: "*10^")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
        var result: [Token] = []
        var i = s.startIndex

        while i < s.endIndex {
            let ch = s[i]
            if ch.isWhitespace { i = s.index(after: i); continue }
            if ch.isNumber || ch == "." {
                var end = i
                var hasDot = false
                while end < s.endIndex && (s[end].isNumber || (s[end] == "." && !hasDot)) {
                    if s[end] == "." { hasDot = true }
                    end = s.index(after: end)
                }
                guard let num = Double(String(s[i..<end])) else { throw CalcError.syntax }
                if let last = result.last, case .rparen = last { result.append(.op("*")) }
                if let last = result.last, case .ident = last { result.append(.op("*")) }
                result.append(.number(num))
                i = end
                continue
            }
            if ch == "π" {
                if let last = result.last, shouldImplicitMultiply(last) { result.append(.op("*")) }
                result.append(.number(.pi))
                i = s.index(after: i)
                continue
            }
            if ch.isLetter {
                var end = i
                while end < s.endIndex && s[end].isLetter { end = s.index(after: end) }
                let word = String(s[i..<end])
                if let last = result.last, shouldImplicitMultiply(last) { result.append(.op("*")) }
                result.append(.ident(word))
                i = end
                continue
            }
            if ch == "(" {
                if let last = result.last, shouldImplicitMultiply(last) {
                    if case .ident = last { /* function call */ } else { result.append(.op("*")) }
                }
                result.append(.lparen)
                i = s.index(after: i)
                continue
            }
            if ch == ")" {
                result.append(.rparen)
                i = s.index(after: i)
                continue
            }
            if "+-*/^".contains(ch) {
                result.append(.op(ch))
                i = s.index(after: i)
                continue
            }
            throw CalcError.syntax
        }
        return result
    }

    private func shouldImplicitMultiply(_ prev: Token) -> Bool {
        switch prev {
        case .number, .rparen: return true
        case .ident(let w): return w == "Ans" || w == "e"
        default: return false
        }
    }

    private struct Parser {
        let tokens: [Token]
        let isDeg: Bool
        let ans: Double
        var pos: Int = 0

        var hasRemaining: Bool { pos < tokens.count }
        var current: Token? { pos < tokens.count ? tokens[pos] : nil }

        mutating func parseExpression() throws -> Double {
            var left = try parseTerm()
            while let tok = current, case .op(let ch) = tok, ch == "+" || ch == "-" {
                pos += 1
                let right = try parseTerm()
                left = ch == "+" ? left + right : left - right
            }
            return left
        }

        mutating func parseTerm() throws -> Double {
            var left = try parsePower()
            while let tok = current, case .op(let ch) = tok, ch == "*" || ch == "/" {
                pos += 1
                let right = try parsePower()
                if ch == "/" && right == 0 { throw CalcError.math }
                left = ch == "*" ? left * right : left / right
            }
            return left
        }

        mutating func parsePower() throws -> Double {
            let base = try parseUnary()
            if let tok = current, case .op("^") = tok {
                pos += 1
                let exp = try parsePower()
                return pow(base, exp)
            }
            return base
        }

        mutating func parseUnary() throws -> Double {
            if let tok = current, case .op(let ch) = tok, ch == "+" || ch == "-" {
                pos += 1
                let val = try parseUnary()
                return ch == "-" ? -val : val
            }
            return try parsePrimary()
        }

        mutating func parsePrimary() throws -> Double {
            guard let tok = current else { throw CalcError.syntax }
            switch tok {
            case .number(let n):
                pos += 1
                return n
            case .lparen:
                pos += 1
                let val = try parseExpression()
                if case .rparen? = current { pos += 1 }
                return val
            case .ident(let name):
                pos += 1
                if name == "Ans" { return ans }
                if name == "e" { return M_E }
                guard case .lparen? = current else { throw CalcError.syntax }
                pos += 1
                let arg = try parseExpression()
                if case .rparen? = current { pos += 1 }
                return try applyFunction(name, arg: arg)
            default:
                throw CalcError.syntax
            }
        }

        private func applyFunction(_ name: String, arg: Double) throws -> Double {
            let toRad: (Double) -> Double = { isDeg ? $0 * .pi / 180.0 : $0 }
            let fromRad: (Double) -> Double = { isDeg ? $0 * 180.0 / .pi : $0 }
            switch name {
            case "sin": return sin(toRad(arg))
            case "cos": return cos(toRad(arg))
            case "tan": return tan(toRad(arg))
            case "asin": return fromRad(asin(arg))
            case "acos": return fromRad(acos(arg))
            case "atan": return fromRad(atan(arg))
            case "log": guard arg > 0 else { throw CalcError.math }; return log10(arg)
            case "ln": guard arg > 0 else { throw CalcError.math }; return log(arg)
            case "sqrt": guard arg >= 0 else { throw CalcError.math }; return sqrt(arg)
            case "cbrt": return cbrt(arg)
            case "fact":
                let n = Int(floor(arg))
                guard n >= 0 && n <= 170 else { throw CalcError.math }
                if n <= 1 { return 1 }
                return (2...n).reduce(1.0) { $0 * Double($1) }
            default:
                throw CalcError.syntax
            }
        }
    }
}
