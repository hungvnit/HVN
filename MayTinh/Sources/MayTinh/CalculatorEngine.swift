import Foundation
import AppKit

enum CalcOperation: String {
    case add = "+", subtract = "-", multiply = "*", divide = "/"

    var symbol: String {
        switch self {
        case .add: return "+"
        case .subtract: return "−"
        case .multiply: return "×"
        case .divide: return "÷"
        }
    }
}

/// Logic giống bản Máy Tính trên web (artifact):
/// số kiểu Việt Nam (1.234,5), dòng biểu thức phía trên, nút xoá lùi.
@MainActor
final class CalculatorEngine: ObservableObject {
    static let shared = CalculatorEngine()

    static let divideByZeroMessage = "Không Thể Chia Cho 0"

    /// Số đang nhập, dạng thô: "-1234.5"
    @Published private(set) var current: String = "0"
    @Published private(set) var previous: String?
    @Published private(set) var operation: CalcOperation?
    @Published private(set) var hasError = false
    private var fresh = false

    // MARK: Hiển thị

    var displayText: String { hasError ? Self.divideByZeroMessage : Self.format(current) }

    var expressionText: String {
        guard let p = previous, let op = operation, !hasError else { return "" }
        return Self.format(p) + " " + op.symbol
    }

    static func format(_ s: String) -> String {
        if s.contains("e") { return s.replacingOccurrences(of: ".", with: ",") }
        let neg = s.hasPrefix("-")
        let body = neg ? String(s.dropFirst()) : s
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        var intPart = String(parts[0])
        var grouped = ""
        while intPart.count > 3 {
            grouped = "." + intPart.suffix(3) + grouped
            intPart = String(intPart.dropLast(3))
        }
        grouped = intPart + grouped
        return (neg ? "-" : "") + grouped + (parts.count > 1 ? "," + parts[1] : "")
    }

    // MARK: Thao tác

    func clear() {
        current = "0"; previous = nil; operation = nil; fresh = false; hasError = false
    }

    private func resetIfError() { if hasError { clear() } }

    func inputDigit(_ d: String) {
        resetIfError()
        if fresh || current == "0" {
            current = d; fresh = false
        } else if current.filter({ $0 != "-" && $0 != "." }).count < 15 {
            current += d
        }
    }

    func inputDecimal() {
        resetIfError()
        if fresh { current = "0"; fresh = false }
        if !current.contains(".") { current += "." }
    }

    func toggleSign() {
        resetIfError()
        guard current != "0" else { return }
        current = current.hasPrefix("-") ? String(current.dropFirst()) : "-" + current
    }

    func percent() {
        resetIfError()
        current = Self.clean((Double(current) ?? 0) / 100)
        fresh = true
    }

    func backspace() {
        resetIfError()
        if fresh { return }
        if current.count > 1 && !(current.count == 2 && current.hasPrefix("-")) {
            current.removeLast()
        } else {
            current = "0"
        }
    }

    func setOperation(_ op: CalcOperation) {
        resetIfError()
        if let p = previous, let o = operation, !fresh {
            guard let r = Self.calc(p, current, o) else { return fail() }
            previous = r; current = r
        } else {
            previous = current
        }
        operation = op
        fresh = true
    }

    func equals() {
        resetIfError()
        guard let p = previous, let o = operation else { return }
        guard let r = Self.calc(p, current, o) else { return fail() }
        current = r; previous = nil; operation = nil; fresh = true
    }

    func copyResult() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(displayText, forType: .string)
    }

    private func fail() {
        hasError = true; previous = nil; operation = nil
    }

    // MARK: Tính toán

    private static func calc(_ a: String, _ b: String, _ op: CalcOperation) -> String? {
        let x = Double(a) ?? 0, y = Double(b) ?? 0
        if op == .divide && y == 0 { return nil }
        let r: Double
        switch op {
        case .add: r = x + y
        case .subtract: r = x - y
        case .multiply: r = x * y
        case .divide: r = x / y
        }
        return clean(r)
    }

    /// Làm tròn 12 chữ số có nghĩa (bỏ sai số kiểu 0,1 + 0,2) và đổi ra chuỗi thô.
    static func clean(_ value: Double) -> String {
        let rounded = Double(String(format: "%.12g", value)) ?? value
        if rounded == 0 { return "0" }
        if abs(rounded) >= 1e15 || abs(rounded) < 1e-12 {
            return String(format: "%.12g", rounded)
        }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = 12
        f.usesSignificantDigits = true
        f.maximumSignificantDigits = 12
        return f.string(from: NSNumber(value: rounded)) ?? String(rounded)
    }
}
