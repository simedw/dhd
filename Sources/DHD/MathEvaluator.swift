import Foundation

struct MathResult {
    let display: String  // formatted for the preview row (e.g. "1,000,000")
    let copy: String     // plain number copied to clipboard (e.g. "1000000")
}

/// Pure-Swift arithmetic evaluator for live launcher previews.
/// Supports +, -, *, /, ^, **, %, parentheses, common functions/constants,
/// and natural-language operators ("200 divided by 5", "20% of 150", "12 times 4").
enum MathEvaluator {
    static func evaluate(_ input: String) -> MathResult? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("=") { text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces) }
        if text.hasSuffix("=") { text = String(text.dropLast()).trimmingCharacters(in: .whitespaces) }
        guard !text.isEmpty, text.count <= 200 else { return nil }

        guard let tokens = tokenize(text), !tokens.isEmpty else { return nil }

        var parser = Parser(tokens: tokens)
        guard let value = parser.parseExpression(),
              parser.isAtEnd,
              parser.didCompute,
              value.isFinite else {
            return nil
        }

        return format(value)
    }

    // MARK: - Formatting

    private static func format(_ raw: Double) -> MathResult? {
        let value = raw == 0 ? 0.0 : raw  // avoid "-0"
        let absVal = abs(value)

        // Use scientific notation for very large or very tiny non-zero numbers.
        if absVal != 0 && (absVal >= 1e15 || absVal < 1e-9) {
            let s = String(format: "%.10g", value)
            return MathResult(display: s, copy: s)
        }

        // Round to 12 significant digits to eliminate IEEE-754 noise like 0.1 + 0.2 = 0.30000000000000004.
        let cleaned = Double(String(format: "%.12g", value)) ?? value
        let finalValue = cleaned == 0 ? 0.0 : cleaned

        let copyFormatter = NumberFormatter()
        copyFormatter.locale = Locale(identifier: "en_US_POSIX")
        copyFormatter.numberStyle = .decimal
        copyFormatter.usesGroupingSeparator = false
        copyFormatter.maximumFractionDigits = 10
        copyFormatter.minimumFractionDigits = 0

        let displayFormatter = NumberFormatter()
        displayFormatter.locale = Locale.current
        displayFormatter.numberStyle = .decimal
        displayFormatter.usesGroupingSeparator = true
        displayFormatter.maximumFractionDigits = 10
        displayFormatter.minimumFractionDigits = 0

        guard let copy = copyFormatter.string(from: NSNumber(value: finalValue)),
              let display = displayFormatter.string(from: NSNumber(value: finalValue)) else {
            return nil
        }
        return MathResult(display: display, copy: copy)
    }

    // MARK: - Tokenizer

    private enum Token: Equatable {
        case number(Double)
        case plus, minus, mul, div, pow, percent, mod, of
        case lparen, rparen
        case constant(Double, standalone: Bool)
        case function(String)
    }

    private static func tokenize(_ s: String) -> [Token]? {
        var tokens: [Token] = []
        let chars = Array(s)
        var i = 0

        while i < chars.count {
            let c = chars[i]

            if c.isWhitespace {
                i += 1
                continue
            }

            // Number (with optional thousands commas and decimal point)
            if c.isASCII && (c.isNumber || (c == "." && i + 1 < chars.count && chars[i + 1].isNumber)) {
                var numStr = ""
                var hasDot = false
                while i < chars.count {
                    let ch = chars[i]
                    if ch.isASCII && ch.isNumber {
                        numStr.append(ch)
                        i += 1
                    } else if ch == "." && !hasDot {
                        hasDot = true
                        numStr.append(ch)
                        i += 1
                    } else if ch == "," && !hasDot && i + 3 < chars.count
                                && chars[i + 1].isNumber && chars[i + 2].isNumber && chars[i + 3].isNumber {
                        i += 1  // skip thousands separator
                    } else {
                        break
                    }
                }
                guard let val = Double(numStr) else { return nil }
                tokens.append(.number(val))
                continue
            }

            // Symbols
            switch c {
            case "+": tokens.append(.plus); i += 1; continue
            case "-", "−": tokens.append(.minus); i += 1; continue
            case "×": tokens.append(.mul); i += 1; continue
            case "÷", "/": tokens.append(.div); i += 1; continue
            case "^": tokens.append(.pow); i += 1; continue
            case "%": tokens.append(.percent); i += 1; continue
            case "(": tokens.append(.lparen); i += 1; continue
            case ")": tokens.append(.rparen); i += 1; continue
            case "π": tokens.append(.constant(.pi, standalone: true)); i += 1; continue
            case "*":
                if i + 1 < chars.count && chars[i + 1] == "*" {
                    tokens.append(.pow)
                    i += 2
                } else {
                    tokens.append(.mul)
                    i += 1
                }
                continue
            default:
                break
            }

            // Words: operators, constants, functions
            if c.isLetter {
                let start = i
                while i < chars.count && chars[i].isLetter { i += 1 }
                let word = String(chars[start..<i]).lowercased()

                switch word {
                case "plus": tokens.append(.plus)
                case "minus": tokens.append(.minus)
                case "times", "x": tokens.append(.mul)
                case "over": tokens.append(.div)
                case "mod": tokens.append(.mod)
                case "of": tokens.append(.of)
                case "pi": tokens.append(.constant(.pi, standalone: true))
                case "e": tokens.append(.constant(M_E, standalone: false))
                case "sqrt", "abs", "sin", "cos", "tan", "log", "ln", "round", "floor", "ceil":
                    tokens.append(.function(word))
                case "divided":
                    // Expect optional "by" after "divided"
                    var j = i
                    while j < chars.count && chars[j].isWhitespace { j += 1 }
                    if j + 2 <= chars.count && String(chars[j..<(j + 2)]).lowercased() == "by"
                        && (j + 2 == chars.count || !chars[j + 2].isLetter) {
                        i = j + 2
                    }
                    tokens.append(.div)
                case "multiplied":
                    var j = i
                    while j < chars.count && chars[j].isWhitespace { j += 1 }
                    if j + 2 <= chars.count && String(chars[j..<(j + 2)]).lowercased() == "by"
                        && (j + 2 == chars.count || !chars[j + 2].isLetter) {
                        i = j + 2
                    }
                    tokens.append(.mul)
                default:
                    return nil
                }
                continue
            }

            // Any unrecognized character -> not a math expression
            return nil
        }

        return tokens
    }

    // MARK: - Recursive-descent parser

    private struct Parser {
        let tokens: [Token]
        var pos = 0
        var didCompute = false  // true once at least one op, function, or constant is evaluated

        var isAtEnd: Bool { pos >= tokens.count }
        var current: Token? { isAtEnd ? nil : tokens[pos] }

        mutating func consume() { pos += 1 }

        mutating func parseExpression() -> Double? {
            parseAdditive()
        }

        private mutating func parseAdditive() -> Double? {
            guard var lhs = parseMultiplicative() else { return nil }
            while let tok = current {
                switch tok {
                case .plus:
                    consume()
                    guard let rhs = parseMultiplicative() else { return nil }
                    lhs += rhs
                    didCompute = true
                case .minus:
                    consume()
                    guard let rhs = parseMultiplicative() else { return nil }
                    lhs -= rhs
                    didCompute = true
                default:
                    return lhs
                }
            }
            return lhs
        }

        private mutating func parseMultiplicative() -> Double? {
            guard var lhs = parsePower() else { return nil }
            while let tok = current {
                switch tok {
                case .mul, .of:
                    consume()
                    guard let rhs = parsePower() else { return nil }
                    lhs *= rhs
                    didCompute = true
                case .div:
                    consume()
                    guard let rhs = parsePower(), rhs != 0 else { return nil }
                    lhs /= rhs
                    didCompute = true
                case .mod:
                    consume()
                    guard let rhs = parsePower(), rhs != 0 else { return nil }
                    lhs = lhs.truncatingRemainder(dividingBy: rhs)
                    didCompute = true
                case .percent:
                    // Disambiguate binary modulo ("10 % 3") vs postfix percent ("20% of 150", "50%")
                    if let next = (pos + 1 < tokens.count ? tokens[pos + 1] : nil),
                       isPrimaryStart(next) {
                        consume()
                        guard let rhs = parsePower(), rhs != 0 else { return nil }
                        lhs = lhs.truncatingRemainder(dividingBy: rhs)
                        didCompute = true
                    } else {
                        consume()
                        lhs /= 100.0
                        didCompute = true
                    }
                case .lparen, .constant, .function:
                    // Implicit multiplication, e.g. "2(3+4)" or "2pi"
                    guard let rhs = parsePower() else { return nil }
                    lhs *= rhs
                    didCompute = true
                default:
                    return lhs
                }
            }
            return lhs
        }

        private mutating func parsePower() -> Double? {
            guard let base = parseUnary() else { return nil }
            if current == .pow {
                consume()
                guard let exp = parsePower() else { return nil }  // right-associative
                didCompute = true
                return Foundation.pow(base, exp)
            }
            return base
        }

        private mutating func parseUnary() -> Double? {
            switch current {
            case .plus:
                consume()
                return parseUnary()
            case .minus:
                consume()
                guard let val = parseUnary() else { return nil }
                return -val
            default:
                return parsePostfix()
            }
        }

        private mutating func parsePostfix() -> Double? {
            guard var val = parsePrimary() else { return nil }
            // Handle postfix % when NOT followed by a primary (e.g. "20% of 150" or "50% + 1")
            while current == .percent {
                let next = pos + 1 < tokens.count ? tokens[pos + 1] : nil
                if let next, isPrimaryStart(next) {
                    break  // leave it for binary modulo in parseMultiplicative
                }
                consume()
                val /= 100.0
                didCompute = true
            }
            return val
        }

        private mutating func parsePrimary() -> Double? {
            guard let tok = current else { return nil }
            switch tok {
            case .number(let n):
                consume()
                return n
            case .constant(let c, let standalone):
                consume()
                if standalone { didCompute = true }
                return c
            case .lparen:
                consume()
                guard let val = parseExpression(), current == .rparen else { return nil }
                consume()
                return val
            case .function(let name):
                consume()
                let arg: Double?
                if current == .lparen {
                    consume()
                    arg = parseExpression()
                    guard current == .rparen else { return nil }
                    consume()
                } else {
                    arg = parseUnary()
                }
                guard let x = arg else { return nil }
                didCompute = true
                return applyFunction(name, x)
            default:
                return nil
            }
        }

        private func isPrimaryStart(_ tok: Token) -> Bool {
            switch tok {
            case .number, .constant, .lparen, .function: return true
            default: return false
            }
        }

        private func applyFunction(_ name: String, _ x: Double) -> Double? {
            switch name {
            case "sqrt": return x >= 0 ? Foundation.sqrt(x) : nil
            case "abs": return Swift.abs(x)
            case "sin": return Foundation.sin(x)
            case "cos": return Foundation.cos(x)
            case "tan": return Foundation.tan(x)
            case "log": return x > 0 ? Foundation.log10(x) : nil
            case "ln": return x > 0 ? Foundation.log(x) : nil
            case "round": return x.rounded()
            case "floor": return Foundation.floor(x)
            case "ceil": return Foundation.ceil(x)
            default: return nil
            }
        }
    }
}
