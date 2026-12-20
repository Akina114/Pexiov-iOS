import SwiftUI
import PexiovCore

/// 极简 SVG path 解析器：支持 M/m、L/l、H/h、V/v、C/c、S/s、Z/z（足以还原启动器图标的矢量路径）。
/// 坐标按 `size` 从 192×192 视口等比缩放。
struct SVGPath {
    let commands: [Command]
    let viewport: CGFloat

    enum Command {
        case move(CGPoint)
        case line(CGPoint)
        case cubic(CGPoint, CGPoint, CGPoint)
        case close
    }

    init(_ d: String, viewport: CGFloat = 192) {
        self.viewport = viewport
        self.commands = Self.parse(d)
    }

    func path(in size: CGSize) -> Path {
        let scale = min(size.width, size.height) / viewport
        var path = Path()
        for command in commands {
            switch command {
            case .move(let p):
                path.move(to: CGPoint(x: p.x * scale, y: p.y * scale))
            case .line(let p):
                path.addLine(to: CGPoint(x: p.x * scale, y: p.y * scale))
            case .cubic(let c1, let c2, let p):
                path.addCurve(
                    to: CGPoint(x: p.x * scale, y: p.y * scale),
                    control1: CGPoint(x: c1.x * scale, y: c1.y * scale),
                    control2: CGPoint(x: c2.x * scale, y: c2.y * scale)
                )
            case .close:
                path.closeSubpath()
            }
        }
        return path
    }

    private enum Token {
        case command(Character)
        case number(CGFloat)
    }

    private static func tokenize(_ d: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(d)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace || ch == "," {
                i += 1
                continue
            }
            if ch.isLetter {
                tokens.append(.command(ch))
                i += 1
                continue
            }
            // 数字：可带符号、小数点、指数
            var j = i
            var hasDigit = false
            if chars[j] == "+" || chars[j] == "-" { j += 1 }
            while j < chars.count, chars[j].isNumber { j += 1; hasDigit = true }
            if j < chars.count, chars[j] == "." {
                j += 1
                while j < chars.count, chars[j].isNumber { j += 1; hasDigit = true }
            }
            if hasDigit, j < chars.count, chars[j] == "e" || chars[j] == "E" {
                var k = j + 1
                if k < chars.count, chars[k] == "+" || chars[k] == "-" { k += 1 }
                var expDigits = false
                while k < chars.count, chars[k].isNumber { k += 1; expDigits = true }
                if expDigits { j = k }
            }
            if hasDigit, let value = Double(String(chars[i..<j])) {
                tokens.append(.number(CGFloat(value)))
                i = j
            } else {
                i += 1
            }
        }
        return tokens
    }

    private static func parse(_ d: String) -> [Command] {
        let tokens = tokenize(d)
        var index = 0
        var commands: [Command] = []
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var previousCommand: Character = " "
        var lastControl: CGPoint?

        func nextNumber() -> CGFloat? {
            guard index < tokens.count else { return nil }
            if case .number(let value) = tokens[index] {
                index += 1
                return value
            }
            return nil
        }

        func peekIsNumber() -> Bool {
            guard index < tokens.count else { return false }
            if case .number = tokens[index] { return true }
            return false
        }

        while index < tokens.count {
            guard case .command(let cmd) = tokens[index] else {
                index += 1
                continue
            }
            index += 1
            let isRelative = cmd.isLowercase
            let upper = Character(cmd.uppercased())

            switch upper {
            case "M":
                var first = true
                while true {
                    guard let x = nextNumber(), let y = nextNumber() else { break }
                    let base = isRelative ? current : CGPoint.zero
                    let point = CGPoint(x: base.x + x, y: base.y + y)
                    if first {
                        commands.append(.move(point))
                        current = point
                        subpathStart = point
                        first = false
                    } else {
                        commands.append(.line(point))
                        current = point
                    }
                    lastControl = nil
                    if !peekIsNumber() { break }
                }

            case "L":
                while peekIsNumber(), let x = nextNumber(), let y = nextNumber() {
                    let point = isRelative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                    commands.append(.line(point))
                    current = point
                    lastControl = nil
                }

            case "H":
                while let x = nextNumber() {
                    let point = CGPoint(x: isRelative ? current.x + x : x, y: current.y)
                    commands.append(.line(point))
                    current = point
                    lastControl = nil
                }

            case "V":
                while let y = nextNumber() {
                    let point = CGPoint(x: current.x, y: isRelative ? current.y + y : y)
                    commands.append(.line(point))
                    current = point
                    lastControl = nil
                }

            case "C":
                while let x1 = nextNumber(), let y1 = nextNumber(),
                      let x2 = nextNumber(), let y2 = nextNumber(),
                      let x = nextNumber(), let y = nextNumber() {
                    let base = isRelative ? current : .zero
                    let c1 = CGPoint(x: base.x + x1, y: base.y + y1)
                    let c2 = CGPoint(x: base.x + x2, y: base.y + y2)
                    let p = CGPoint(x: base.x + x, y: base.y + y)
                    commands.append(.cubic(c1, c2, p))
                    lastControl = c2
                    current = p
                }

            case "S":
                while let x2 = nextNumber(), let y2 = nextNumber(),
                      let x = nextNumber(), let y = nextNumber() {
                    let base = isRelative ? current : .zero
                    let wasCurve = previousCommand == "C" || previousCommand == "c" || previousCommand == "S" || previousCommand == "s"
                    let c1: CGPoint
                    if wasCurve, let lc = lastControl {
                        c1 = CGPoint(x: 2 * current.x - lc.x, y: 2 * current.y - lc.y)
                    } else {
                        c1 = current
                    }
                    let c2 = CGPoint(x: base.x + x2, y: base.y + y2)
                    let p = CGPoint(x: base.x + x, y: base.y + y)
                    commands.append(.cubic(c1, c2, p))
                    lastControl = c2
                    current = p
                    previousCommand = cmd
                }

            case "Z":
                commands.append(.close)
                current = subpathStart
                lastControl = nil

            default:
                break
            }
            previousCommand = cmd
        }
        return commands
    }
}

/// 启动器图标前景：白色 P（来自 Android 原版 ic_launcher_foreground.xml 的 pathData）。
struct PexiovLogoShape: Shape {
    static let pathData = "M144.58,76.12c-5.75,28.81-42.87,39.56-62.73,43.3-2.44.46-4.25,2.52-4.41,5l-1.88,30.01c-.13,2.12-1.91,3.77-4.04,3.75l-2.67-.03-2.81-.03c-2.19-.03-3.95-1.81-3.95-4l.08-76.24c0-2.22,1.82-4.02,4.04-3.99l10.15.12c2.28.03,4.08,1.96,3.94,4.24l-1.21,19.51c-.23,3.63,3.12,6.48,6.66,5.63,18.11-4.32,40.6-13.46,43.94-30.14.92-4.61-.57-6.91-1.96-8.39-8.4-8.95-36.67-13.14-54.79-12.04-2.11.13-3.95-1.42-4.2-3.52h0s-.02-.16-.02-.16c-.23-2.16,1.29-4.11,3.45-4.39,13.05-1.72,51.7-5.96,66.69,9.99,5.39,5.72,7.36,13.12,5.71,21.38Z"

    func path(in rect: CGRect) -> Path {
        SVGPath(Self.pathData).path(in: rect.size)
    }
}

/// 关于页应用图标：纯青底 + 白色 P（整个 108dp 画布口径，前景 0.84 净缩放）。
@MainActor
struct AppIconView: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            Color(hex: 0x80E3E0)
            PexiovLogoShape()
                .fill(Color.white)
                .scaleEffect(0.84)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}
