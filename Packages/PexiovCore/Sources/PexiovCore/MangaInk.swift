import Foundation

/// 一次嵌字排版计划（对应原版 `MangaPlan`）：实际放入的译文气泡、被跳过气泡与漏字区域。
public struct MangaPlan: Equatable, Sendable {
    public var placed: [MangaBubble]
    public var skipped: [MangaBubble]
    public var gaps: [MangaBox]

    public init(placed: [MangaBubble], skipped: [MangaBubble], gaps: [MangaBox]) {
        self.placed = placed
        self.skipped = skipped
        self.gaps = gaps
    }

    public var incomplete: Bool { !gaps.isEmpty || !skipped.isEmpty }
}

/// 译文本地排版引擎（移植自原版 `MangaInk.kt`）：
/// 在像素图上检测气泡纸面与笔画，把识图服务给的框吸附到本机字迹、拆开连体气泡，
/// 只擦除字迹和抗锯齿边缘，保留线稿、网点与边框。
///
/// 像素使用 ARGB 打包（`0xAARRGGBB`），按画面左上为原点、行优先排列。
public final class MangaInk {
    public struct Patch: Equatable, Sendable {
        /// 修补后的像素区域（像素坐标，而非 0–1000 归一化坐标）。
        public let bounds: MangaBox
        public let ink: UInt32
        public let paper: UInt32
        public let bold: Bool
        public let density: Float

        public init(bounds: MangaBox, ink: UInt32, paper: UInt32, bold: Bool, density: Float) {
            self.bounds = bounds
            self.ink = ink
            self.paper = paper
            self.bold = bold
            self.density = density
        }
    }

    private static let darkTone = 115
    private static let lightInk = 154
    private static let white: UInt32 = 0xFFFF_FFFF

    private let pixels: [UInt32]
    private let w: Int
    private let h: Int
    private let scale: Double
    private let pad: Int
    private var work: [Int]
    private var mark: [UInt8]
    private var scanned: [UInt8]

    public init?(pixels: [UInt32], width: Int, height: Int) {
        guard width > 0, height > 0, pixels.count == width * height else { return nil }
        self.pixels = pixels
        self.w = width
        self.h = height
        self.scale = Double(max(width, height)) / 1200.0
        self.pad = max(1, Int((5.0 * self.scale).rounded()))
        self.work = [Int](repeating: 0, count: width * height)
        self.mark = [UInt8](repeating: 0, count: width * height)
        self.scanned = [UInt8](repeating: 0, count: width * height)
    }

    // MARK: - 坐标与像素工具

    private func toPixels(_ box: MangaBox) -> MangaBox {
        MangaBox(
            left: box.left * w / 1000,
            top: box.top * h / 1000,
            right: box.right * w / 1000,
            bottom: box.bottom * h / 1000
        )
    }

    private func normalized(_ box: MangaBox) -> MangaBox {
        MangaBox(
            left: box.left * 1000 / w,
            top: box.top * 1000 / h,
            right: box.right * 1000 / w,
            bottom: box.bottom * 1000 / h
        )
    }

    private func expand(_ box: MangaBox, _ p: Int) -> MangaBox {
        MangaBox(
            left: max(0, box.left - p),
            top: max(0, box.top - p),
            right: min(w, box.right + p),
            bottom: min(h, box.bottom + p)
        )
    }

    private func distance(_ a: UInt32, _ b: UInt32) -> Int {
        max(
            abs(Int(a & 0xFF) - Int(b & 0xFF)),
            max(
                abs(Int((a >> 8) & 0xFF) - Int((b >> 8) & 0xFF)),
                abs(Int((a >> 16) & 0xFF) - Int((b >> 16) & 0xFF))
            )
        )
    }

    private func luma(_ color: UInt32) -> Int {
        let r = Int((color >> 16) & 0xFF)
        let g = Int((color >> 8) & 0xFF)
        let b = Int(color & 0xFF)
        return (r * 77 + g * 150 + b * 29) >> 8
    }

    @inline(__always)
    private func visit(_ box: MangaBox, _ action: (Int) -> Void) {
        guard box.top < box.bottom, box.left < box.right else { return }
        for y in box.top..<box.bottom {
            let row = y * w
            for p in (row + box.left)..<(row + box.right) {
                action(p)
            }
        }
    }

    /// 队列复用，同一块连通域中的点只入队一次。
    private func flood(_ start: Int, _ box: MangaBox, _ value: UInt8, _ next: UInt8) -> Int {
        var tail = 0
        func add(_ i: Int) {
            if mark[i] == value {
                mark[i] = next
                work[tail] = i
                tail += 1
            }
        }
        add(start)
        var front = 0
        while front < tail {
            let p = work[front]
            front += 1
            let x = p % w
            if x > box.left { add(p - 1) }
            if x + 1 < box.right { add(p + 1) }
            if p >= (box.top + 1) * w { add(p - w) }
            if p < (box.bottom - 1) * w { add(p + w) }
        }
        return tail
    }

    private func bounds(_ count: Int) -> MangaBox {
        var l = w
        var r = 0
        var t = h
        var b = 0
        for j in 0..<count {
            let p = work[j]
            let x = p % w
            let y = p / w
            l = min(x, l)
            r = max(x, r)
            t = min(y, t)
            b = max(y, b)
        }
        return MangaBox(left: l, top: t, right: r + 1, bottom: b + 1)
    }

    // MARK: - 本地字迹提示

    /// 浅底通过气泡内部孔洞找字，深底再独立检查反白笔画。
    public func hints() -> [MangaBox] {
        let page = MangaBox(left: 0, top: 0, right: w, bottom: h)
        for i in scanned.indices { scanned[i] = 0 }
        visit(page) { p in
            mark[p] = distance(pixels[p], Self.white) < 23 ? 1 : 0
        }
        var out: [MangaBox] = []
        var budget = w * h * 3
        for y in 0..<h {
            for x in 0..<w {
                let p = y * w + x
                if scanned[p] != 0 || mark[p] != 1 || out.count >= 96 || budget <= 0 { continue }
                let n = flood(p, page, 1, 2)
                for j in 0..<n { scanned[work[j]] = 1 }
                if n < max(150, w * h / 900) { continue }
                let box = bounds(n)
                if Double(n) < Double(box.area) * 0.38 || box.area > w * h / 4 || min(box.width, box.height) < 4 * pad {
                    continue
                }
                budget -= box.area
                // 只有本气泡的纸面能围成字。别的白块不能隔断外部填充，否则会重复提取其他气泡和画面。
                visit(box) { i in mark[i] = 0 }
                for j in 0..<n { mark[work[j]] = 4 }
                var holes: [MangaBox] = []
                // 不碰其它白色区域的标记。通过外部填充去掉与气泡外缘相连的非白色像素。
                let left = box.left
                let right = box.right - 1
                for yy in box.top..<box.bottom {
                    _ = flood(yy * w + left, box, 0, 5)
                    _ = flood(yy * w + right, box, 0, 5)
                }
                for xx in left...right {
                    _ = flood(box.top * w + xx, box, 0, 5)
                    _ = flood((box.bottom - 1) * w + xx, box, 0, 5)
                }
                visit(box) { i in
                    if mark[i] == 0 {
                        let size = flood(i, box, 0, 6)
                        if size >= 3, Double(size) < Double(box.area) * 0.16 {
                            var hasInk = false
                            for j in 0..<size where distance(pixels[work[j]], Self.white) > 102 {
                                hasInk = true
                                break
                            }
                            if hasInk {
                                let glyph = bounds(size)
                                if max(glyph.width, glyph.height) <= 16 * pad {
                                    holes.append(glyph)
                                }
                            }
                        }
                    }
                }
                visit(box) { i in
                    mark[i] = (scanned[i] == 0 && distance(pixels[i], Self.white) < 23) ? 1 : 0
                }
                if holes.count >= 2, holes.count <= 1100 {
                    splitLetters(holes, &out, 0)
                }
            }
        }
        out.append(contentsOf: lightInkHints(page))
        // 优先保留能安全清字的区域，先去重再交给识图服务。
        var seen = Set<MangaBox>()
        let unique = out.enumerated().filter { seen.insert($0.element).inserted }
            .sorted { lhs, rhs in
                if lhs.element.area != rhs.element.area { return lhs.element.area > rhs.element.area }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
        var selected: [MangaBox] = []
        for box in unique {
            if box.area > 200_000 || min(box.width, box.height) < 5 { continue }
            if selected.contains(where: { $0.conflicts(box) }) { continue }
            guard let patch = clean(MangaBubble(box: box, text: "", vertical: false)) else { continue }
            if min(patch.bounds.width, patch.bounds.height) < 2 * pad { continue }
            // 彩稿气泡的白色描边会摊薄笔画占比，淡色纸面的门槛相应放宽。
            let tinted = distance(patch.paper, Self.white) > 40
            let minimum = tinted ? 0.05 : 0.115
            if distance(patch.ink, patch.paper) >= 160, Double(patch.density) >= minimum {
                selected.append(box)
            }
            if selected.count == 48 { break }
        }
        return selected.sorted { lhs, rhs in
            if lhs.top != rhs.top { return lhs.top < rhs.top }
            if lhs.left != rhs.left { return lhs.left < rhs.left }
            if lhs.right != rhs.right { return lhs.right < rhs.right }
            return lhs.bottom < rhs.bottom
        }
    }

    private func splitLetters(_ holes: [MangaBox], _ out: inout [MangaBox], _ depth: Int) {
        guard holes.count >= 2 else { return }
        let rect = MangaBox(
            left: holes.map(\.left).min() ?? 0,
            top: holes.map(\.top).min() ?? 0,
            right: holes.map(\.right).max() ?? 0,
            bottom: holes.map(\.bottom).max() ?? 0
        )
        if min(rect.width, rect.height) < pad * 2 || rect.area < 18 * pad * pad { return }
        if depth < 6 {
            // 连体气泡中相隔超过一个字距的两组文字分别排版。
            for axis in 0...1 {
                func start(_ b: MangaBox) -> Int { axis == 0 ? b.top : b.left }
                func end(_ b: MangaBox) -> Int { axis == 0 ? b.bottom : b.right }
                let ordered = holes.enumerated().sorted { lhs, rhs in
                    let a = start(lhs.element)
                    let b = start(rhs.element)
                    return a != b ? a < b : lhs.offset < rhs.offset
                }.map(\.element)
                guard let first = ordered.first else { continue }
                var edge = end(first)
                var widest = 0
                var cut = 0
                for i in 1..<ordered.count {
                    let gap = start(ordered[i]) - edge
                    if gap > widest && (gap > 3 * pad || (gap >= pad && staggered(ordered, i, axis))) {
                        cut = i
                        widest = gap
                    }
                    edge = max(edge, end(ordered[i]))
                }
                if cut > 0 {
                    splitLetters(Array(ordered.prefix(cut)), &out, depth + 1)
                    splitLetters(Array(ordered.dropFirst(cut)), &out, depth + 1)
                    return
                }
            }
        }
        out.append(normalized(rect))
    }

    // 斜向连体气泡两侧的文字投影往往相交，只有明显错开的两组长字列才拆开。
    private func staggered(_ ordered: [MangaBox], _ split: Int, _ axis: Int) -> Bool {
        func start(_ b: MangaBox) -> Int { axis == 0 ? b.left : b.top }
        func end(_ b: MangaBox) -> Int { axis == 0 ? b.right : b.bottom }
        let a = ordered.prefix(split)
        let b = ordered.dropFirst(split)
        guard !a.isEmpty, !b.isEmpty else { return false }
        let a0 = a.map(start).min() ?? 0
        let a1 = a.map(end).max() ?? 0
        let b0 = b.map(start).min() ?? 0
        let b1 = b.map(end).max() ?? 0
        let shortest = min(a1 - a0, b1 - b0)
        return shortest >= 6 * pad && Double(min(a1, b1) - max(a0, b0)) < Double(shortest) * 0.52
    }

    // 透明黑底会和人物轮廓、网点连在一起，改从周围有暗色留白的亮笔画出发。
    private func lightInkHints(_ page: MangaBox) -> [MangaBox] {
        var strokes: [MangaBox] = []
        let margin = max(1, Int((Double(pad) * 0.8).rounded()))
        visit(page) { i in
            mark[i] = luma(pixels[i]) >= Self.lightInk ? 1 : 0
        }
        for y in 0..<h {
            for x in 0..<w where strokes.count < 4096 {
                let start = y * w + x
                if mark[start] != 1 { continue }
                let count = flood(start, page, 1, 2)
                if count < 3 || count > 64 * pad * pad { continue }
                let stroke = bounds(count)
                if max(stroke.width, stroke.height) > 8 * pad { continue }
                var solid = 0
                for j in 0..<count where luma(pixels[work[j]]) > 203 { solid += 1 }
                if solid < 2 { continue }
                let test = expand(stroke, margin)
                var dark = 0
                visit(test) { if luma(pixels[$0]) < Self.darkTone { dark += 1 } }
                if Double(dark) >= Double(test.area) * 0.55 { strokes.append(stroke) }
            }
        }
        // 由上往下扫描，只检查仍可能相邻的笔画。横、竖排都允许断笔和列间距。
        var parent = Array(0..<strokes.count)
        func root(_ index: Int) -> Int {
            var i = index
            while i != parent[i] {
                parent[i] = parent[parent[i]]
                i = parent[i]
            }
            return i
        }
        let gap = Int((Double(pad) * 2.2).rounded())
        if strokes.count > 1 {
            for i in strokes.indices {
                let a = strokes[i]
                for j in stride(from: i - 1, through: 0, by: -1) {
                    let b = strokes[j]
                    if b.top + 8 * pad + gap < a.top { break }
                    if a.top - b.bottom <= gap && max(a.left - b.right, b.left - a.right) <= gap {
                        parent[root(i)] = root(j)
                    }
                }
            }
        }
        var order: [Int] = []
        var groups: [Int: [Int]] = [:]
        for i in strokes.indices {
            let r = root(i)
            if groups[r] == nil {
                order.append(r)
                groups[r] = []
            }
            groups[r]?.append(i)
        }
        var boxes: [MangaBox] = []
        for r in order {
            guard let group = groups[r], (3...1100).contains(group.count) else { continue }
            let subset = group.map { strokes[$0] }
            splitLetters(subset, &boxes, 0)
            if boxes.count >= 96 { break }
        }
        return boxes.filter { candidate in
            let box = toPixels(candidate)
            if min(box.width, box.height) < 3 * pad || max(box.width, box.height) < 10 * pad { return false }
            let surround = expand(box, pad)
            var dark = 0
            var white = 0
            visit(surround) { if luma(pixels[$0]) < Self.darkTone { dark += 1 } }
            visit(box) {
                let tone = luma(pixels[$0])
                if tone < Self.darkTone { dark -= 1 }
                if tone > 203 { white += 1 }
            }
            return Double(dark) > Double(surround.area - box.area) * 0.74 && Double(white) >= Double(box.area) * 0.055
        }
    }

    // MARK: - 擦字

    /// 取框里占比最高的几种底色。彩稿气泡有渐变或白描边时，主色未必是真的纸面，交给调用方逐个试。
    private func papers(_ box: MangaBox) -> [UInt32] {
        var counts = [Int](repeating: 0, count: 4096)
        var red = [Int](repeating: 0, count: 4096)
        var green = [Int](repeating: 0, count: 4096)
        var blue = [Int](repeating: 0, count: 4096)
        visit(box) { p in
            let c = pixels[p]
            let bin = Int(((c >> 12) & 0xF00) | ((c >> 8) & 0xF0) | ((c >> 4) & 0xF))
            counts[bin] += 1
            red[bin] += Int((c >> 16) & 0xFF)
            green[bin] += Int((c >> 8) & 0xFF)
            blue[bin] += Int(c & 0xFF)
        }
        let total = max(box.area, 1)
        let candidates = counts.indices
            .filter { counts[$0] * 100 >= total * 12 }
            .sorted { lhs, rhs in
                if counts[lhs] != counts[rhs] { return counts[lhs] > counts[rhs] }
                return lhs < rhs
            }
            .prefix(3)
        return candidates.map { bin in
            let n = counts[bin]
            return 0xFF00_0000
                | (UInt32(red[bin] / n) << 16)
                | (UInt32(green[bin] / n) << 8)
                | UInt32(blue[bin] / n)
        }
    }

    /// 先试原坐标，再按本机字迹校准。所有试算不改像素，失败时保留底图。
    public func plan(_ rows: [MangaBubble]) -> MangaPlan {
        let hints = hints()
        var placed: [MangaBubble] = []
        var occupied: [MangaBox] = []
        var skipped: [MangaBubble] = []
        func place(_ row: MangaBubble) -> Bool {
            guard let patch = clean(row) else { return false }
            if occupied.contains(where: { $0.overlap(patch.bounds) > 0 }) { return false }
            if placed.contains(where: { $0.box.conflicts(row.box) }) { return false }
            placed.append(row)
            occupied.append(patch.bounds)
            return true
        }
        let adjusted = MangaLettering.align(rows, hints: hints)
        for (index, row) in rows.enumerated() {
            let split = MangaLettering.splitCombined(row, hints: hints)
            if split.count == 2 && clean(row) == nil && placed.count + 2 <= 64 {
                for part in split where !place(part) {
                    skipped.append(part)
                }
            } else if placed.count >= 64 || (!place(adjusted[index]) && (adjusted[index] == row || !place(row))) {
                skipped.append(row)
            }
        }
        // 仅补有明确字迹且尚未排入译文的位置。画面纹理或小装饰不主动当作对白。
        let gaps = hints.filter { hint in
            let area = toPixels(hint)
            return max(area.width, area.height) >= pad * 11
                && area.area >= 52 * pad * pad
                && placed.allSatisfy { !$0.box.conflicts(hint) }
                && occupied.allSatisfy { $0.overlap(area) <= 0 }
        }
        return MangaPlan(placed: placed, skipped: skipped, gaps: gaps)
    }

    /// 仅探测是否能安全清字，不修改像素。
    public func clean(_ bubble: MangaBubble) -> Patch? {
        cleanImpl(bubble, output: nil)
    }

    /// 清理气泡原字并写入输出像素缓冲（与 `pixels` 同尺寸）。
    public func clean(_ bubble: MangaBubble, into output: inout [UInt32]) -> Patch? {
        guard output.count == w * h else { return nil }
        return output.withUnsafeMutableBufferPointer { buffer in
            cleanImpl(bubble, output: buffer.baseAddress)
        }
    }

    /// 仅修补字迹及其抗锯齿边缘，不把气泡当成实心矩形。坐标始终参考未修改的页面。
    private func cleanImpl(_ bubble: MangaBubble, output: UnsafeMutablePointer<UInt32>?) -> Patch? {
        let box = toPixels(bubble.box)
        if min(box.width, box.height) < 3 { return nil }
        let papers = papers(box)
        if papers.isEmpty { return cleanLightInk(box, bubble.bold, output) }
        if let first = papers.first, luma(first) < Self.darkTone {
            if let patch = cleanLightInk(box, bubble.bold, output) { return patch }
        }
        for bg in papers {
            if let patch = cleanPaper(box, bg, bubble.bold, output) { return patch }
        }
        return cleanBlock(box, bubble.bold, output)
    }

    /// 彩稿气泡的兜底：白描边和深色字连成一片、甚至贴着气泡边框时，按框擦掉框内的非纸面像素。
    /// 只有框外一圈仍是同一纸面（说明框住的确实是气泡里的字）才动手。
    private func cleanBlock(_ box: MangaBox, _ bold: Bool, _ output: UnsafeMutablePointer<UInt32>?) -> Patch? {
        let search = expand(box, pad)
        let ring = expand(box, pad * 2)
        // 框外一圈应当是均匀的纸面；用它定底色，避免把框里的白色描边当成纸。
        var counts = [Int](repeating: 0, count: 4096)
        var red = [Int](repeating: 0, count: 4096)
        var green = [Int](repeating: 0, count: 4096)
        var blue = [Int](repeating: 0, count: 4096)
        var ringTotal = 0
        visit(ring) { p in
            let x = p % w
            let y = p / w
            if x >= search.left && x < search.right && y >= search.top && y < search.bottom { return }
            let c = pixels[p]
            let bin = Int(((c >> 12) & 0xF00) | ((c >> 8) & 0xF0) | ((c >> 4) & 0xF))
            counts[bin] += 1
            red[bin] += Int((c >> 16) & 0xFF)
            green[bin] += Int((c >> 8) & 0xFF)
            blue[bin] += Int(c & 0xFF)
            ringTotal += 1
        }
        guard ringTotal > 0 else { return nil }
        var bestBin = 0
        var bestCount = -1
        for i in counts.indices where counts[i] > bestCount {
            bestCount = counts[i]
            bestBin = i
        }
        let bin = bestBin
        if Double(counts[bin]) < Double(ringTotal) * 0.6 { return nil }
        let n = counts[bin]
        let bg = 0xFF00_0000
            | (UInt32(red[bin] / n) << 16)
            | (UInt32(green[bin] / n) << 8)
            | UInt32(blue[bin] / n)
        if luma(bg) < Self.darkTone { return nil }
        var count = 0
        var dark = 0
        var peak = 0
        var ink: UInt32 = 0
        var l = w
        var t = h
        var r = 0
        var b = 0
        visit(search) { p in
            let c = pixels[p]
            let delta = distance(c, bg)
            if delta > 42 {
                mark[p] = 1
                count += 1
                if luma(c) < Self.darkTone { dark += 1 }
                if delta > peak {
                    peak = delta
                    ink = c
                }
                let x = p % w
                let y = p / w
                if x < l { l = x }
                if x + 1 > r { r = x + 1 }
                if y < t { t = y }
                if y + 1 > b { b = y + 1 }
            } else {
                mark[p] = 0
            }
        }
        if count < 4 || Double(count) > Double(search.area) * 0.7 || peak < 83 || dark < max(8, count / 20) {
            return nil
        }
        let letters = MangaBox(left: l, top: t, right: r, bottom: b)
        if letters.left <= search.left || letters.top <= search.top
            || letters.right >= search.right || letters.bottom >= search.bottom {
            return nil
        }
        if output != nil {
            visit(search) { p in
                if mark[p] != 1 { return }
                let x = p % w
                let y = p / w
                let y0 = max(search.top, y - 1)
                let y1 = min(search.bottom - 1, y + 1)
                let x0 = max(search.left, x - 1)
                let x1 = min(search.right - 1, x + 1)
                if y0 <= y1 && x0 <= x1 {
                    for yy in y0...y1 {
                        for xx in x0...x1 {
                            let i = yy * w + xx
                            if distance(pixels[i], bg) > 20 { output?[i] = bg }
                        }
                    }
                }
            }
        }
        let density = Double(dark) / Double(max(letters.area, 1))
        return Patch(
            bounds: letters,
            ink: ink,
            paper: bg,
            bold: bold || density > 0.29,
            density: Float(density)
        )
    }

    /// 浅底（白纸或彩稿里的淡色气泡）上擦字。带描边的彩稿字块会连同描边一起清掉。
    private func cleanPaper(_ box: MangaBox, _ bg: UInt32, _ bold: Bool, _ output: UnsafeMutablePointer<UInt32>?) -> Patch? {
        let region = expand(box, pad * 6)
        let search = expand(box, pad)
        let maxGlyph = min(16 * pad, max(box.width, box.height) + pad)
        visit(region) { p in mark[p] = distance(pixels[p], bg) > 42 ? 1 : 0 }
        var l = w
        var t = h
        var r = 0
        var b = 0
        var contrast = 0
        var ink: UInt32 = 0
        var total = 0
        var strokes = 0
        visit(search) { p in
            if mark[p] != 1 { return }
            let count = flood(p, region, 1, 2)
            let glyph = bounds(count)
            if glyph.left <= region.left || glyph.top <= region.top
                || glyph.right >= region.right || glyph.bottom >= region.bottom
                || Double(glyph.overlap(search)) < Double(glyph.area) * 0.45
                || glyph.width > 8 * glyph.height + pad || glyph.height > 8 * glyph.width + pad {
                return
            }
            var peak = 0
            var darkest: UInt32 = 0
            var dark = 0
            for j in 0..<count {
                let c = pixels[work[j]]
                let delta = distance(c, bg)
                if delta > peak {
                    peak = delta
                    darkest = c
                }
                if luma(c) < Self.darkTone { dark += 1 }
            }
            if peak < 83 { return }
            // 彩稿气泡常用「深色字 + 白描边」：描边和字连成一大块，整块擦回底色，粗细只看深色笔画。
            let block = max(glyph.width, glyph.height) > maxGlyph
            if block && Double(dark) < Double(count) * 0.04 { return }
            if peak > contrast {
                contrast = peak
                ink = darkest
            }
            for j in 0..<count { mark[work[j]] = 3 }
            total += count
            strokes += block ? dark : count
            l = min(l, glyph.left)
            r = max(r, glyph.right)
            t = min(t, glyph.top)
            b = max(b, glyph.bottom)
        }
        let letters = MangaBox(left: l, top: t, right: r, bottom: b)
        if total < 4 || Double(total) > Double(box.area) * 0.8 || letters.overlap(box) == 0 { return nil }
        let frame = expand(letters, max(pad / 2, 1))
        // 留在框内的粗线大多是画面或边框。遇到它们时保留原图。
        var obstacle = 0
        visit(letters) { p in
            if mark[p] == 2 && distance(pixels[p], bg) > 96 { obstacle += 1 }
        }
        if Double(obstacle) > Double(letters.area) * 0.018 { return nil }
        if output != nil {
            visit(frame) { p in
                if mark[p] != 3 { return }
                var y = p - w
                while y <= p + w {
                    if y >= 0 && y < w * h {
                        let lo = max(0, y - 1)
                        let hi = min(w * h - 1, y + 1)
                        if lo <= hi {
                            for i in lo...hi where mark[i] != 2 {
                                output?[i] = bg
                            }
                        }
                    }
                    y += w
                }
            }
        }
        let density = Double(strokes) / Double(max(letters.area, 1))
        return Patch(
            bounds: frame,
            ink: ink,
            paper: bg,
            bold: bold || density > 0.29,
            density: Float(density)
        )
    }

    /// 反白字仅修补高亮笔画和相邻的浅色毛边。深色线稿和网点不参与擦除。
    private func cleanLightInk(_ box: MangaBox, _ bold: Bool, _ output: UnsafeMutablePointer<UInt32>?) -> Patch? {
        let search = expand(box, max(1, pad / 2))
        let region = expand(search, 3 * pad)
        var dark = 0
        var paper = 0
        visit(region) { p in
            let level = luma(pixels[p])
            mark[p] = level >= Self.lightInk ? 1 : 0
            if level < Self.darkTone {
                dark += 1
                paper += level
            }
        }
        if Double(dark) < Double(region.area) * 0.47 { return nil }
        var l = w
        var t = h
        var r = 0
        var b = 0
        var total = 0
        var peak = 0
        var ink: UInt32 = 0
        visit(search) { p in
            if mark[p] != 1 { return }
            let size = flood(p, region, 1, 2)
            let glyph = bounds(size)
            if glyph.left <= region.left || glyph.right >= region.right || glyph.top <= region.top
                || glyph.bottom >= region.bottom || max(glyph.width, glyph.height) > 12 * pad
                || Double(glyph.overlap(search)) < Double(glyph.area) * 0.65 {
                return
            }
            var brightest = 0
            for j in 0..<size {
                let color = pixels[work[j]]
                let value = luma(color)
                if value > peak {
                    peak = value
                    ink = color
                }
                brightest = max(brightest, value)
            }
            if brightest < 194 { return }
            for j in 0..<size { mark[work[j]] = 3 }
            total += size
            l = min(l, glyph.left)
            t = min(t, glyph.top)
            r = max(r, glyph.right)
            b = max(b, glyph.bottom)
        }
        let letters = MangaBox(left: l, top: t, right: r, bottom: b)
        if total < 4 || Double(total) > Double(box.area) * 0.55 || letters.overlap(box) == 0 { return nil }
        let density = Double(total) / Double(max(letters.area, 1))
        if density < 0.07 || density > 0.56 || Double(letters.overlap(box)) < Double(box.area) * 0.32 { return nil }
        let frame = expand(letters, max(1, pad / 2))
        let mean = paper / max(dark, 1)
        if output != nil {
            visit(frame) { p in
                if mark[p] == 3 {
                    var y = p - w
                    while y <= p + w {
                        if y >= 0 && y < w * h {
                            let lo = max(0, y - 1)
                            let hi = min(w * h - 1, y + 1)
                            if lo <= hi {
                                for i in lo...hi where mark[i] == 0 && luma(pixels[i]) >= Self.darkTone {
                                    mark[i] = 4
                                }
                            }
                        }
                        y += w
                    }
                }
            }
            visit(frame) { p in
                if mark[p] >= 3 {
                    output?[p] = nearbyPaper(p, region, mean)
                }
            }
        }
        return Patch(
            bounds: frame,
            ink: ink,
            paper: gray(mean),
            bold: bold || density > 0.275,
            density: Float(density)
        )
    }

    // 沿四个方向寻找笔画两侧最接近的样本，尽量延续线条和网点。
    private func nearbyPaper(_ p: Int, _ region: MangaBox, _ mean: Int) -> UInt32 {
        let x = p % w
        let y = p / w
        var chosen = gray(mean)
        var best = Int.max
        for axis in 0...3 {
            let dx = axis == 1 ? 0 : 1
            let dy = axis == 0 ? 0 : (axis == 3 ? -1 : 1)
            var first = -1
            var second = -1
            for step in 1...(2 * pad + 2) {
                let fy = y - step * dy
                if first < 0 && x - step * dx >= region.left && fy >= region.top && fy < region.bottom {
                    let i = p - step * (dx + dy * w)
                    if i >= 0, i < w * h, mark[i] == 0, luma(pixels[i]) < Self.darkTone { first = i }
                }
                let sy = y + step * dy
                if second < 0 && x + step * dx < region.right && sy >= region.top && sy < region.bottom {
                    let i = p + step * (dx + dy * w)
                    if i >= 0, i < w * h, mark[i] == 0, luma(pixels[i]) < Self.darkTone { second = i }
                }
                if first < 0 || second < 0 { continue }
                let a = pixels[first]
                let b = pixels[second]
                let score = step * 6 + distance(a, b)
                if score < best {
                    best = score
                    chosen = (x + y) % 2 == 0 ? a : b
                }
                break
            }
        }
        return chosen
    }

    private func gray(_ value: Int) -> UInt32 {
        let clamped = UInt32(max(0, min(255, value)))
        return 0xFF00_0000 | (clamped * 0x010101)
    }
}
