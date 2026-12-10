import AppKit
import CoreGraphics

/// 逐像素渲染的五种材质国旗。
/// 与其他特色样式的矢量绘制不同，材质效果（折射、掐丝、套印、磨砂、笔触）需要按像素计算，
/// 因此按实际像素尺寸超采样渲染一次位图并缓存，菜单栏重绘只做一次贴图，不会重复计算。
enum CountryFlagMaterial: String, CaseIterable, Sendable {
    /// 液态玻璃琉璃：桶形凸镜折射与微色散、底部透射焦散、月牙镜面高光与全反射亮棱。
    case liquidGlass
    /// 景泰蓝彩釉：釉色重映射与窑变，沿色界生成受光鎏金掐丝、釉面暗槽与细微开片。
    case cloisonneEnamel
    /// Risograph 孔版印刷：5 个专色通道在米白棉纸上正片叠底错位套印，带干爽油墨颗粒。
    case risograph
    /// 立体磨砂亚克力：柔雾磨砂正面，底缘 2pt 透出旗面底色的半透明侧壁与冰白倒角亮脊。
    case frostedAcrylic
    /// 厚涂油画：亚麻画布上三层方向性刚毛笔触重绘全旗，带冷暖色偏与颜料受光亮脊。
    case impastoOil
}

enum CountryFlagMaterialRenderer {
    /// 内部渲染的最小画布高度（像素）；小尺寸先超采样再盒式缩小，细节不会糊成色块。
    private static let minimumInternalHeight = 168

    /// 生成指定像素尺寸的材质国旗。`flag` 为空时使用中性灰旗面。
    static func render(
        _ material: CountryFlagMaterial,
        flag: NSImage?,
        seed: String,
        pixelWidth: Int,
        pixelHeight: Int
    ) -> CGImage? {
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        let factor = min(8, max(1, Int((Double(minimumInternalHeight) / Double(pixelHeight)).rounded(.up))))
        let layout = Layout(width: pixelWidth * factor, height: pixelHeight * factor, factor: factor)
        let source = rasterize(flag, width: layout.fw, height: layout.fh)
        let seedValue = seed.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let output: Canvas = switch material {
        case .liquidGlass: liquidGlass(source, layout)
        case .cloisonneEnamel: cloisonne(source, layout)
        case .risograph: risograph(source, layout)
        case .frostedAcrylic: frostedAcrylic(source, layout)
        case .impastoOil: impastoOil(source, layout, seed: UInt64(seedValue) &+ 42)
        }
        return output.makeImage(factor: factor)
    }
}

// MARK: - 基础数学

private struct V3 {
    var x: Float, y: Float, z: Float
    init(_ x: Float, _ y: Float, _ z: Float) { self.x = x; self.y = y; self.z = z }
    static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: V3, s: Float) -> V3 { V3(a.x * s, a.y * s, a.z * s) }
    static func * (a: V3, b: V3) -> V3 { V3(a.x * b.x, a.y * b.y, a.z * b.z) }
    var lum: Float { 0.299 * x + 0.587 * y + 0.114 * z }
    var clamped: V3 { V3(clamp01(x), clamp01(y), clamp01(z)) }
    func dot(_ b: V3) -> Float { x * b.x + y * b.y + z * b.z }
    var normalized: V3 { self * (1 / max(dot(self).squareRoot(), 1e-6)) }
}

private let white = V3(1, 1, 1)

@inline(__always) private func clamp01(_ v: Float) -> Float { min(max(v, 0), 1) }
@inline(__always) private func mix(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * t }
@inline(__always) private func mixf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) private func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    let t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3 - 2 * t)
}
@inline(__always) private func sq(_ v: Float) -> Float { v * v }
private func saturate(_ c: V3, _ k: Float) -> V3 {
    let l = c.lum
    return (V3(l, l, l) + (c - V3(l, l, l)) * k).clamped
}
private func screen(_ a: V3, _ b: V3) -> V3 { white - (white - a) * (white - b) }

private func hash(_ x: Int, _ y: Int, _ s: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ s &* 1_442_695_041)
    h = (h ^ (h >> 13)) &* 1_274_126_177
    h ^= h >> 16
    return Float(h & 0xFFFFFF) / Float(0xFFFFFF)
}

private func valueNoise(_ x: Float, _ y: Float, _ s: Int) -> Float {
    let fx = x.rounded(.down), fy = y.rounded(.down)
    let x0 = Int(fx), y0 = Int(fy)
    var tx = x - fx, ty = y - fy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    return mixf(
        mixf(hash(x0, y0, s), hash(x0 + 1, y0, s), tx),
        mixf(hash(x0, y0 + 1, s), hash(x0 + 1, y0 + 1, s), tx),
        ty
    )
}

private func fbm(_ x: Float, _ y: Float, _ s: Int, octaves: Int = 3) -> Float {
    var amplitude: Float = 0.5, frequency: Float = 1, sum: Float = 0, norm: Float = 0
    for i in 0..<octaves {
        sum += amplitude * valueNoise(x * frequency, y * frequency, s + i * 17)
        norm += amplitude
        amplitude *= 0.5
        frequency *= 2.03
    }
    return sum / norm
}

private func roundedRectDistance(_ px: Float, _ py: Float, _ cx: Float, _ cy: Float, _ hw: Float, _ hh: Float, _ r: Float) -> Float {
    let qx = abs(px - cx) - hw + r, qy = abs(py - cy) - hh + r
    return (sq(max(qx, 0)) + sq(max(qy, 0))).squareRoot() + min(max(qx, qy), 0) - r
}

private func hsv(_ c: V3) -> (h: Float, s: Float, v: Float) {
    let mx = max(c.x, c.y, c.z), mn = min(c.x, c.y, c.z), d = mx - mn
    var h: Float = 0
    if d > 1e-5 {
        if mx == c.x { h = 60 * fmodf((c.y - c.z) / d, 6) }
        else if mx == c.y { h = 60 * ((c.z - c.x) / d + 2) }
        else { h = 60 * ((c.x - c.y) / d + 4) }
    }
    if h < 0 { h += 360 }
    return (h, mx > 0 ? d / mx : 0, mx)
}

private struct SeededRandom {
    var state: UInt64
    mutating func next() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float((state >> 33) & 0xFFFFFF) / Float(0xFFFFFF)
    }
}

// MARK: - 画布与布局

/// 画布内的物体框：左右上留少量边距，底部多留给投影与亚克力侧壁。
private struct Layout {
    let w: Int, h: Int, factor: Int
    let fw: Int, fh: Int
    let ox: Float, oy: Float
    let cx: Float, cy: Float, hw: Float, hh: Float
    /// 物体高度，所有比例尺寸都以它为基准。
    let s: Float

    init(width: Int, height: Int, factor: Int) {
        w = width
        h = height
        self.factor = factor
        let hf = Float(height)
        ox = (hf * 0.05).rounded()
        oy = (hf * 0.04).rounded()
        fw = max(4, width - Int(ox) * 2)
        fh = max(3, Int((hf * 0.86).rounded()))
        hw = Float(fw) / 2
        hh = Float(fh) / 2
        cx = ox + hw
        cy = oy + hh
        s = Float(fh)
    }
}

private struct Canvas {
    let w: Int, h: Int
    var c: [V3]
    var a: [Float]

    init(_ w: Int, _ h: Int) {
        self.w = w
        self.h = h
        c = Array(repeating: V3(0, 0, 0), count: w * h)
        a = Array(repeating: 0, count: w * h)
    }

    @inline(__always) func at(_ x: Int, _ y: Int) -> V3 {
        c[min(max(y, 0), h - 1) * w + min(max(x, 0), w - 1)]
    }

    /// 像素中心位于 i+0.5 的双线性采样。
    func sample(_ fx: Float, _ fy: Float) -> V3 {
        let x = fx - 0.5, y = fy - 0.5
        let x0f = x.rounded(.down), y0f = y.rounded(.down)
        let x0 = Int(x0f), y0 = Int(y0f)
        let tx = x - x0f, ty = y - y0f
        return mix(mix(at(x0, y0), at(x0 + 1, y0), tx), mix(at(x0, y0 + 1), at(x0 + 1, y0 + 1), tx), ty)
    }

    mutating func over(_ i: Int, _ col: V3, _ alpha: Float) {
        let a0 = a[i]
        let out = alpha + a0 * (1 - alpha)
        guard out > 0 else { return }
        c[i] = (col * alpha + c[i] * (a0 * (1 - alpha))) * (1 / out)
        a[i] = out
    }

    /// 盒式缩小到目标尺寸并输出预乘 sRGB 位图。
    func makeImage(factor: Int) -> CGImage? {
        let ow = w / factor, oh = h / factor
        var bytes = [UInt8](repeating: 0, count: ow * oh * 4)
        let n = Float(factor * factor)
        for y in 0..<oh {
            for x in 0..<ow {
                var r: Float = 0, g: Float = 0, b: Float = 0, al: Float = 0
                for yy in 0..<factor {
                    for xx in 0..<factor {
                        let i = (y * factor + yy) * w + (x * factor + xx)
                        let alpha = a[i]
                        r += c[i].x * alpha
                        g += c[i].y * alpha
                        b += c[i].z * alpha
                        al += alpha
                    }
                }
                let o = (y * ow + x) * 4
                bytes[o] = UInt8(clamp01(r / n) * 255 + 0.5)
                bytes[o + 1] = UInt8(clamp01(g / n) * 255 + 0.5)
                bytes[o + 2] = UInt8(clamp01(b / n) * 255 + 0.5)
                bytes[o + 3] = UInt8(clamp01(al / n) * 255 + 0.5)
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: ow,
            height: oh,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: ow * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}

private func blurValues(_ source: [Float], _ w: Int, _ h: Int, _ r: Int) -> [Float] {
    guard r > 0 else { return source }
    var a = source, b = source
    let norm = 1 / Float(2 * r + 1)
    for _ in 0..<3 {
        for y in 0..<h {
            let row = y * w
            var acc: Float = 0
            for k in -r...r { acc += a[row + min(max(k, 0), w - 1)] }
            for x in 0..<w {
                b[row + x] = acc * norm
                acc += a[row + min(x + r + 1, w - 1)] - a[row + max(x - r, 0)]
            }
        }
        for x in 0..<w {
            var acc: Float = 0
            for k in -r...r { acc += b[min(max(k, 0), h - 1) * w + x] }
            for y in 0..<h {
                a[y * w + x] = acc * norm
                acc += b[min(y + r + 1, h - 1) * w + x] - b[max(y - r, 0) * w + x]
            }
        }
    }
    return a
}

private func blurred(_ canvas: Canvas, _ r: Int) -> Canvas {
    guard r > 0 else { return canvas }
    var out = canvas
    let xs = blurValues(canvas.c.map(\.x), canvas.w, canvas.h, r)
    let ys = blurValues(canvas.c.map(\.y), canvas.w, canvas.h, r)
    let zs = blurValues(canvas.c.map(\.z), canvas.w, canvas.h, r)
    for i in 0..<canvas.c.count { out.c[i] = V3(xs[i], ys[i], zs[i]) }
    return out
}

private func sampleValue(_ values: [Float], _ w: Int, _ h: Int, _ fx: Float, _ fy: Float) -> Float {
    let x = fx - 0.5, y = fy - 0.5
    let x0f = x.rounded(.down), y0f = y.rounded(.down)
    let x0 = Int(x0f), y0 = Int(y0f)
    let tx = x - x0f, ty = y - y0f
    func value(_ xx: Int, _ yy: Int) -> Float {
        guard xx >= 0, yy >= 0, xx < w, yy < h else { return 0 }
        return values[yy * w + xx]
    }
    return mixf(mixf(value(x0, y0), value(x0 + 1, y0), tx), mixf(value(x0, y0 + 1), value(x0 + 1, y0 + 1), tx), ty)
}

private func dropShadow(_ out: inout Canvas, mask: [Float], blur: Int, offset: Int, opacity: Float) {
    let w = out.w, h = out.h
    var shifted = [Float](repeating: 0, count: w * h)
    for y in 0..<h where y - offset >= 0 && y - offset < h {
        for x in 0..<w { shifted[y * w + x] = mask[(y - offset) * w + x] }
    }
    let m = blurValues(shifted, w, h, max(1, blur))
    let color = V3(0.10, 0.08, 0.06)
    for i in 0..<(w * h) where m[i] > 0.001 { out.over(i, color, m[i] * opacity) }
}

/// 把国旗等比填充裁切到物体框尺寸，返回自上而下的像素行。
private func rasterize(_ flag: NSImage?, width: Int, height: Int) -> Canvas {
    var canvas = Canvas(width, height)
    for i in 0..<(width * height) { canvas.a[i] = 1 }
    guard let flag,
          flag.size.width > 0, flag.size.height > 0,
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
              data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        for i in 0..<(width * height) { canvas.c[i] = V3(0.62, 0.62, 0.62) }
        return canvas
    }
    context.interpolationQuality = .high
    let graphics = NSGraphicsContext(cgContext: context, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let scale = max(CGFloat(width) / flag.size.width, CGFloat(height) / flag.size.height)
    let drawn = NSSize(width: flag.size.width * scale, height: flag.size.height * scale)
    NSColor(calibratedWhite: 0.62, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    flag.draw(
        in: NSRect(x: (CGFloat(width) - drawn.width) / 2, y: (CGFloat(height) - drawn.height) / 2, width: drawn.width, height: drawn.height),
        from: .zero,
        operation: .sourceOver,
        fraction: 1
    )
    NSGraphicsContext.restoreGraphicsState()
    guard let data = context.data else { return canvas }
    let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
    for i in 0..<(width * height) {
        let alpha = max(Float(pixels[i * 4 + 3]) / 255, 1e-4)
        canvas.c[i] = V3(
            Float(pixels[i * 4]) / 255 / alpha,
            Float(pixels[i * 4 + 1]) / 255 / alpha,
            Float(pixels[i * 4 + 2]) / 255 / alpha
        ).clamped
    }
    return canvas
}

private func shapeMask(_ l: Layout, _ distance: (Float, Float) -> Float) -> [Float] {
    var mask = [Float](repeating: 0, count: l.w * l.h)
    for y in 0..<l.h {
        for x in 0..<l.w { mask[y * l.w + x] = clamp01(0.5 - distance(Float(x) + 0.5, Float(y) + 0.5)) }
    }
    return mask
}

// MARK: - 1. 液态玻璃琉璃

private func liquidGlass(_ f: Canvas, _ l: Layout) -> Canvas {
    var out = Canvas(l.w, l.h)
    let s = l.s
    let radius = s * 0.16
    func sd(_ x: Float, _ y: Float) -> Float { roundedRectDistance(x, y, l.cx, l.cy, l.hw, l.hh, radius) }
    dropShadow(&out, mask: shapeMask(l, sd), blur: Int(s * 0.035), offset: Int(s * 0.035), opacity: 0.34)
    let soft = blurred(f, max(1, Int(s * 0.06)))
    let edgeWidth = s * 0.15
    for y in 0..<l.h {
        for x in 0..<l.w {
            let px = Float(x) + 0.5, py = Float(y) + 0.5
            let d = sd(px, py)
            if d > 1 { continue }
            let coverage = clamp01(0.5 - d), inset = max(-d, 0)
            var nx = sd(px + 1, py) - sd(px - 1, py), ny = sd(px, py + 1) - sd(px, py - 1)
            let nl = max((nx * nx + ny * ny).squareRoot(), 1e-5)
            nx /= nl
            ny /= nl
            let t = clamp01(1 - inset / edgeWidth), t2 = t * t
            // 整体桶形凸镜：中心略放大。
            let qx = (px - l.cx) / l.hw, qy = (py - l.cy) / l.hh
            let lens: Float = 0.90 + 0.035 * (qx * qx + qy * qy)
            var sx = l.cx + (px - l.cx) * lens, sy = l.cy + (py - l.cy) * lens
            // 边缘折射：采样点向内拉，并让红蓝通道微微错开。
            let displacement = t2 * t * s * 0.045
            sx -= nx * displacement
            sy -= ny * displacement
            let dispersion = t2 * s * 0.005
            let lx = sx - l.ox, ly = sy - l.oy
            var col = V3(
                f.sample(lx - nx * dispersion, ly - ny * dispersion).x,
                f.sample(lx, ly).y,
                f.sample(lx + nx * dispersion, ly + ny * dispersion).z
            )
            col = saturate(col, 1.14) * 1.02
            col = col * (1 - 0.24 * t2 * t)
            // 底部透射焦散：汇聚国旗本色。
            let fromBottom = (l.cy + l.hh) - py, hx = (px - l.cx) / l.hw
            let band = exp(-sq((fromBottom - s * 0.11) / (s * 0.06))) * pow(max(1 - hx * hx, 0), 1.3)
            let spot = exp(-sq((fromBottom - s * 0.08) / (s * 0.026))) * exp(-sq(hx / 0.42))
            let caustic = saturate(soft.sample(px - l.ox, Float(l.fh) - s * 0.14), 1.7)
            col = screen(col, (caustic * (band * 0.55 + spot * 0.70)).clamped)
            // 顶部月牙镜面高光。
            let outer = sq((px - l.cx) / (l.hw * 0.84)) + sq((py - (l.cy - l.hh * 0.60)) / (l.hh * 0.46))
            let inner = sq((px - l.cx) / (l.hw * 0.98)) + sq((py - (l.cy - l.hh * 0.47)) / (l.hh * 0.50))
            let crescent = smoothstep(1.03, 0.95, outer) * smoothstep(0.93, 1.03, inner)
            col = mix(col, white, crescent * (0.30 + 0.45 * smoothstep(l.cy, l.cy - l.hh, py)))
            // 全反射内亮棱与外缘细线。
            let rimWidth = max(s * 0.0065, Float(l.factor) * 0.45)
            let rim = exp(-sq((inset - max(s * 0.014, rimWidth * 1.6)) / rimWidth))
            col = mix(col, white, clamp01(rim * (0.28 + 0.55 * max(-ny, 0) + 0.45 * max(ny, 0))))
            col = col * (1 - 0.30 * exp(-sq(inset / max(s * 0.004, Float(l.factor) * 0.35))))
            out.over(y * l.w + x, col.clamped, coverage)
        }
    }
    return out
}

// MARK: - 2. 景泰蓝彩釉

private func enamel(_ c: V3) -> (Int, V3) {
    let (h, s, v) = hsv(c)
    if s < 0.28 || v < 0.22 {
        if v > 0.62 { return (0, V3(0.925, 0.885, 0.790)) }      // 象牙
        if v < 0.32 { return (1, V3(0.135, 0.120, 0.115)) }      // 乌金黑釉
        return (2, V3(0.62, 0.60, 0.56))
    }
    if h < 18 || h >= 330 { return (3, V3(0.700, 0.150, 0.110)) } // 朱砂
    if h < 42 { return (4, V3(0.820, 0.430, 0.120)) }              // 琥珀
    if h < 72 { return (5, V3(0.880, 0.690, 0.200)) }              // 鸡油黄
    if h < 170 { return (6, V3(0.050, 0.470, 0.350)) }             // 翠绿
    if h < 262 {
        if v > 0.75 && s < 0.65 { return (7, V3(0.300, 0.540, 0.780)) } // 天青
        return (8, V3(0.070, 0.210, 0.540))                        // 宝蓝
    }
    return (9, V3(0.400, 0.170, 0.440))
}

private func cloisonne(_ f: Canvas, _ l: Layout) -> Canvas {
    var out = Canvas(l.w, l.h)
    let s = l.s, fw = l.fw, fh = l.fh
    let radius = s * 0.07
    func sd(_ x: Float, _ y: Float) -> Float { roundedRectDistance(x, y, l.cx, l.cy, l.hw, l.hh, radius) }
    var raw = [Int](repeating: 0, count: fw * fh)
    var palette = [V3](repeating: V3(0, 0, 0), count: 10)
    for i in 0..<(fw * fh) {
        let (label, color) = enamel(f.c[i])
        raw[i] = label
        palette[label] = color
    }
    // 3×3 众数滤波，清理抗锯齿边缘的杂色。
    var label = raw
    var counts = [Int](repeating: 0, count: 10)
    for y in 0..<fh {
        for x in 0..<fw {
            for k in 0..<10 { counts[k] = 0 }
            for dy in -1...1 {
                for dx in -1...1 {
                    counts[raw[min(max(y + dy, 0), fh - 1) * fw + min(max(x + dx, 0), fw - 1)]] += 1
                }
            }
            var best = raw[y * fw + x]
            for k in 0..<10 where counts[k] > counts[best] { best = k }
            label[y * fw + x] = best
        }
    }
    // 色界距离场（倒角距离变换）。
    var distance = [Float](repeating: 1e6, count: fw * fh)
    for y in 0..<fh {
        for x in 0..<fw {
            let v = label[y * fw + x]
            if (x > 0 && label[y * fw + x - 1] != v) || (x < fw - 1 && label[y * fw + x + 1] != v)
                || (y > 0 && label[(y - 1) * fw + x] != v) || (y < fh - 1 && label[(y + 1) * fw + x] != v) {
                distance[y * fw + x] = 0.5
            }
        }
    }
    let diagonal: Float = 1.4142
    for y in 0..<fh {
        for x in 0..<fw {
            var v = distance[y * fw + x]
            if x > 0 { v = min(v, distance[y * fw + x - 1] + 1) }
            if y > 0 {
                v = min(v, distance[(y - 1) * fw + x] + 1)
                if x > 0 { v = min(v, distance[(y - 1) * fw + x - 1] + diagonal) }
                if x < fw - 1 { v = min(v, distance[(y - 1) * fw + x + 1] + diagonal) }
            }
            distance[y * fw + x] = v
        }
    }
    for y in stride(from: fh - 1, through: 0, by: -1) {
        for x in stride(from: fw - 1, through: 0, by: -1) {
            var v = distance[y * fw + x]
            if x < fw - 1 { v = min(v, distance[y * fw + x + 1] + 1) }
            if y < fh - 1 {
                v = min(v, distance[(y + 1) * fw + x] + 1)
                if x < fw - 1 { v = min(v, distance[(y + 1) * fw + x + 1] + diagonal) }
                if x > 0 { v = min(v, distance[(y + 1) * fw + x - 1] + diagonal) }
            }
            distance[y * fw + x] = v
        }
    }
    // 合成掐丝距离：内部色界 + 外缘金边。
    var wire = [Float](repeating: 40, count: l.w * l.h)
    var mask = [Float](repeating: 0, count: l.w * l.h)
    let ox = Int(l.ox), oy = Int(l.oy)
    for y in 0..<l.h {
        for x in 0..<l.w {
            let d = sd(Float(x) + 0.5, Float(y) + 0.5)
            mask[y * l.w + x] = clamp01(0.5 - d)
            if d > 2 { continue }
            let lx = x - ox, ly = y - oy
            let inner = (lx >= 0 && ly >= 0 && lx < fw && ly < fh) ? distance[ly * fw + lx] : 40
            wire[y * l.w + x] = min(inner, max(-d, 0) * 0.72, 40)
        }
    }
    wire = blurValues(wire, l.w, l.h, 1)
    dropShadow(&out, mask: mask, blur: Int(s * 0.03), offset: Int(s * 0.03), opacity: 0.32)
    // 小尺寸时掐丝保留约三分之一个输出像素宽：能看出金线，又不会盖住条纹等细密色块。
    let halfWire = max(s * 0.0115, Float(l.factor) * 0.32)
    let light = V3(-0.45, -0.65, 0.62).normalized
    let halfway = (light + V3(0, 0, 1)).normalized
    let cell = s * 0.075
    let count = l.w * l.h
    for y in 0..<l.h {
        for x in 0..<l.w {
            let i = y * l.w + x
            guard mask[i] > 0 else { continue }
            let px = Float(x) + 0.5, py = Float(y) + 0.5
            let lx = min(max(x - ox, 0), fw - 1), ly = min(max(y - oy, 0), fh - 1)
            let w = wire[i]
            // 釉色与低频窑变。
            let kind = label[ly * fw + lx]
            var col = palette[kind]
            col = col * (0.82 + 0.26 * fbm(px / (s * 0.35), py / (s * 0.35), 11 + kind * 3))
            col = mix(col, col * V3(0.92, 0.98, 1.06), fbm(px / (s * 0.2), py / (s * 0.2), 77) * 0.5)
            // 釉面暗槽。
            col = col * (0.58 + 0.42 * smoothstep(halfWire, halfWire + s * 0.016, w))
            // 极细瓷釉开片。
            let gx = Int((px / cell).rounded(.down)), gy = Int((py / cell).rounded(.down))
            var f1: Float = 1e9, f2: Float = 1e9
            for oy in -1...1 {
                for ox in -1...1 {
                    let fx = (Float(gx + ox) + hash(gx + ox, gy + oy, 5)) * cell
                    let fy = (Float(gy + oy) + hash(gx + ox, gy + oy, 9)) * cell
                    let dd = (sq(px - fx) + sq(py - fy)).squareRoot()
                    if dd < f1 { f2 = f1; f1 = dd } else if dd < f2 { f2 = dd }
                }
            }
            let crack = smoothstep(1.3, 0.2, f2 - f1) * smoothstep(0.35, 0.65, fbm(px / (s * 0.25), py / (s * 0.25), 31))
            col = col * (1 - crack * (kind == 0 ? 0.11 : 0.07))
            col = mix(col, white, 0.08 * smoothstep(l.cy + l.hh * 0.2, l.cy - l.hh, py))
            // 受光鎏金掐丝。
            let wireAlpha = smoothstep(halfWire + 0.8, halfWire - 0.8, w)
            if wireAlpha > 0 {
                var gx2 = wire[min(i + 1, count - 1)] - wire[max(i - 1, 0)]
                var gy2 = wire[min(i + l.w, count - 1)] - wire[max(i - l.w, 0)]
                let gl = max((gx2 * gx2 + gy2 * gy2).squareRoot(), 1e-5)
                gx2 /= gl
                gy2 /= gl
                let slope = min(w / halfWire, 0.97)
                let normal = V3(gx2 * slope, gy2 * slope, (1 - slope * slope).squareRoot())
                let diffuse = max(normal.dot(light), 0)
                let specular = pow(max(normal.dot(halfway), 0), 28)
                let gold = mix(V3(0.40, 0.27, 0.08), V3(0.88, 0.69, 0.31), diffuse) + V3(1, 0.95, 0.75) * (specular * 0.9)
                col = mix(col, gold.clamped, wireAlpha)
            }
            out.over(i, col.clamped, mask[i])
        }
    }
    return out
}

// MARK: - 3. Risograph 孔版印刷

private let rizoPaper = V3(0.965, 0.948, 0.905)
private let rizoInks: [V3] = [
    V3(0.93, 0.19, 0.21), // 红
    V3(0.00, 0.46, 0.74), // 蓝
    V3(1.00, 0.86, 0.00), // 黄
    V3(0.00, 0.62, 0.45), // 绿
    V3(0.12, 0.12, 0.15)  // 黑
]

private func inkLayer(_ ink: V3, _ coverage: Float) -> V3 { white - (white - ink) * coverage }

private func risograph(_ f: Canvas, _ l: Layout) -> Canvas {
    var out = Canvas(l.w, l.h)
    let s = l.s
    // 1. 先把国旗颜色聚类压平，素材自带的渐变不会让同一色块跨阈值换墨。
    var centers: [V3] = [], weights: [Float] = []
    var flat = f.c
    for i in 0..<flat.count {
        let c = f.c[i]
        var best = -1, bestDistance: Float = 0.018
        for (k, m) in centers.enumerated() {
            let d = m - c
            let dd = d.dot(d)
            if dd < bestDistance { bestDistance = dd; best = k }
        }
        if best < 0 {
            centers.append(c)
            weights.append(1)
            best = centers.count - 1
        } else {
            weights[best] += 1
            centers[best] = centers[best] + (c - centers[best]) * (1 / weights[best])
        }
        flat[i] = centers[best]
    }
    let minimumWeight = Float(flat.count) * 0.0006
    for i in 0..<flat.count {
        var best = 0, bestDistance: Float = 1e9
        for (k, m) in centers.enumerated() where weights[k] > minimumWeight {
            let d = m - flat[i]
            let dd = d.dot(d)
            if dd < bestDistance { bestDistance = dd; best = k }
        }
        flat[i] = centers[best]
    }
    // 2. 每种颜色分解为最多两种专色的网点覆盖率（正片叠底模型）。
    struct Combo { var coverage: [Float]; var color: V3; var penalty: Float }
    let levels: [Float] = [0.4, 0.7, 1.0]
    var combos = [Combo(coverage: [0, 0, 0, 0, 0], color: rizoPaper, penalty: 0)]
    for i in 0..<5 {
        for c in levels {
            var cv: [Float] = [0, 0, 0, 0, 0]
            cv[i] = c
            combos.append(Combo(coverage: cv, color: rizoPaper * inkLayer(rizoInks[i], c), penalty: 0))
        }
    }
    for i in 0..<5 {
        for j in (i + 1)..<5 {
            for ci in levels {
                for cj in levels {
                    var cv: [Float] = [0, 0, 0, 0, 0]
                    cv[i] = ci
                    cv[j] = cj
                    combos.append(Combo(
                        coverage: cv,
                        color: rizoPaper * inkLayer(rizoInks[i], ci) * inkLayer(rizoInks[j], cj),
                        penalty: 0.012
                    ))
                }
            }
        }
    }
    var cache: [Int: Int] = [:]
    var layers = [[Float]](repeating: [Float](repeating: 0, count: flat.count), count: 5)
    for i in 0..<flat.count {
        let c = flat[i]
        let key = Int(c.x * 31) << 10 | Int(c.y * 31) << 5 | Int(c.z * 31)
        let best: Int
        if let cached = cache[key] {
            best = cached
        } else {
            var bestIndex = 0, bestDistance: Float = 1e9
            for (k, combo) in combos.enumerated() {
                let d = combo.color - c
                let dd = 2 * d.x * d.x + 4 * d.y * d.y + 3 * d.z * d.z + combo.penalty
                if dd < bestDistance { bestDistance = dd; bestIndex = k }
            }
            cache[key] = bestIndex
            best = bestIndex
        }
        for k in 0..<5 { layers[k][i] = combos[best].coverage[k] }
    }
    // 3. 米白棉纸：比印面略大一圈，露出纸边。
    let margin = s * 0.045
    let radius = s * 0.02
    let paperHW = l.hw, paperHH = l.hh
    func sd(_ x: Float, _ y: Float) -> Float { roundedRectDistance(x, y, l.cx, l.cy, paperHW, paperHH, radius) }
    let mask = shapeMask(l, sd)
    dropShadow(&out, mask: mask, blur: Int(s * 0.02), offset: Int(s * 0.018), opacity: 0.22)
    let printX = l.ox + margin, printY = l.oy + margin
    let scaleX = Float(l.fw) / (Float(l.fw) - margin * 2), scaleY = Float(l.fh) / (Float(l.fh) - margin * 2)
    let unit = max(s / 300, 0.5)
    let offsets: [(Float, Float)] = [(3.2, -2.0), (-3.0, 2.4), (1.4, 3.2), (-2.2, -2.8), (2.4, 1.2)]
    let grainSize = max(unit * 1.1, 0.9)
    for y in 0..<l.h {
        for x in 0..<l.w {
            let i = y * l.w + x
            guard mask[i] > 0 else { continue }
            let px = Float(x) + 0.5, py = Float(y) + 0.5
            var col = rizoPaper * (0.985 + 0.03 * fbm(px / (unit * 3), py / (unit * 3), 3) - 0.015 * fbm(px / (s * 0.1), py / (s * 0.1), 4))
            for k in 0..<5 {
                let jx = (valueNoise(px / (unit * 2.2), py / (unit * 2.2), 100 + k) - 0.5) * 1.4 * unit
                let jy = (valueNoise(px / (unit * 2.2), py / (unit * 2.2), 200 + k) - 0.5) * 1.4 * unit
                let lx = (px - printX - offsets[k].0 * unit + jx) * scaleX
                let ly = (py - printY - offsets[k].1 * unit + jy) * scaleY
                var coverage = sampleValue(layers[k], l.fw, l.fh, lx, ly)
                if coverage <= 0.001 { continue }
                // 干爽油墨颗粒、偶发漏墨与滚筒压墨不均。
                let grain = clamp01(0.90 + 0.30 * (valueNoise(px / grainSize, py / grainSize, 300 + k) - 0.5) * 2 - 0.06 * hash(x, y, k))
                let speck: Float = hash(x, y, 50 + k) < 0.035 ? 0.35 : 1
                let roller = 0.88 + 0.12 * fbm(px / (s * 0.4), py / (s * 0.15), 400 + k)
                coverage *= grain * speck * roller
                col = col * inkLayer(rizoInks[k], clamp01(coverage))
            }
            out.over(i, col.clamped, mask[i])
        }
    }
    return out
}

// MARK: - 4. 立体磨砂亚克力

private func frostedAcrylic(_ f: Canvas, _ l: Layout) -> Canvas {
    var out = Canvas(l.w, l.h)
    let s = l.s
    let thickness = s * 0.11
    let radius = s * 0.12
    let faceHH = l.hh - thickness / 2
    let faceCY = l.cy - thickness / 2
    let faceTop = faceCY - faceHH
    func sd(_ x: Float, _ y: Float) -> Float { roundedRectDistance(x, y, l.cx, faceCY, l.hw, faceHH, radius) }
    let frost = blurred(f, max(1, Int(s * 0.007)))
    let edge = blurred(f, max(1, Int(s * 0.03)))
    var mask = [Float](repeating: 0, count: l.w * l.h)
    var wallDepth = [Float](repeating: -1, count: l.w * l.h)
    let step: Float = 0.5
    for y in 0..<l.h {
        for x in 0..<l.w {
            let px = Float(x) + 0.5, py = Float(y) + 0.5
            let d = sd(px, py)
            if d < 0.5 { mask[y * l.w + x] = clamp01(0.5 - d) }
            if d < -0.5 { continue }
            // 侧壁：正面沿 y 向下挤出 thickness，覆盖率取整段挤出的最小距离。
            guard py > faceCY else { continue }
            var depth: Float = 0, minimum: Float = 1e9, first: Float = -1
            while depth <= thickness {
                let dd = sd(px, py - depth)
                minimum = min(minimum, dd)
                if dd < 0 && first < 0 { first = depth }
                depth += step
            }
            if minimum < 0.5 {
                wallDepth[y * l.w + x] = max(first, 0)
                mask[y * l.w + x] = max(mask[y * l.w + x], clamp01(0.5 - minimum))
            }
        }
    }
    dropShadow(&out, mask: mask, blur: Int(s * 0.04), offset: Int(s * 0.035), opacity: 0.34)
    let ice = V3(0.93, 0.975, 1.0)
    let bevel = s * 0.03
    let ridgeWidth = max(s * 0.0055, Float(l.factor) * 0.4)
    let flagScaleY = Float(l.fh) / (faceHH * 2)
    for y in 0..<l.h {
        for x in 0..<l.w {
            let i = y * l.w + x
            guard mask[i] > 0 else { continue }
            let px = Float(x) + 0.5, py = Float(y) + 0.5
            let d = sd(px, py)
            var col: V3
            var alpha = mask[i]
            if d < 0 {
                let inset = -d
                var ny = sd(px, py + 1) - sd(px, py - 1)
                let nx = sd(px + 1, py) - sd(px - 1, py)
                ny /= max((nx * nx + ny * ny).squareRoot(), 1e-5)
                let lx = px - l.ox, ly = (py - faceTop) * flagScaleY
                col = saturate(frost.sample(lx, ly), 0.92)
                let yn = clamp01(ly / Float(l.fh))
                col = mix(col, white, 0.17 + 0.08 * (1 - yn))
                // 柔雾磨砂结晶颗粒与零星闪点。
                col = col * (1 + (hash(x, y, 1) - 0.5) * 0.10 + (valueNoise(px / 1.8, py / 1.8, 2) - 0.5) * 0.08)
                if hash(x, y, 3) > 0.994 { col = mix(col, white, 0.35) }
                // 倒角与冰白亮脊，底缘最亮。
                if inset < bevel { col = mix(col, ice, (1 - inset / bevel) * (0.10 + 0.18 * max(-ny, 0))) }
                let ridge = exp(-sq((inset - max(bevel * 0.45, ridgeWidth * 1.5)) / ridgeWidth))
                col = mix(col, ice, clamp01(ridge * (0.30 + 0.60 * max(ny, 0) + 0.25 * max(-ny, 0))))
                col = col * (1 - 0.18 * exp(-sq(inset / max(s * 0.003, Float(l.factor) * 0.3))))
            } else {
                // 侧壁：忠实透出旗面底边颜色，越往下越深。
                let v = clamp01(max(wallDepth[i], 0) / thickness)
                let bottom = saturate(edge.sample(px - l.ox, Float(l.fh) - s * 0.03), 1.25)
                col = bottom * (0.86 - 0.32 * v) + bottom * (0.20 * (1 - v))
                col = mix(col, ice, 0.10 * (1 - v))
                let ux = (px - l.cx) / l.hw
                col = col * (1 - 0.28 * pow(abs(ux), 10))
                col = mix(col, ice, 0.30 * exp(-sq((v - 0.90) / 0.05)))
                col = col * (1 - 0.35 * smoothstep(0.93, 1.0, v))
                alpha *= 0.94
            }
            out.over(i, col.clamped, alpha)
        }
    }
    return out
}

// MARK: - 5. 厚涂油画

private func impastoOil(_ f: Canvas, _ l: Layout, seed: UInt64) -> Canvas {
    var out = Canvas(l.w, l.h)
    let s = l.s, fw = l.fw, fh = l.fh
    var random = SeededRandom(state: seed)
    let smooth = blurred(f, max(1, Int(s * 0.012)))
    // 结构张量：求色界走向，中细笔沿色界勾形。
    var angle = [Float](repeating: 0, count: fw * fh), strength = [Float](repeating: 0, count: fw * fh)
    for y in 0..<fh {
        for x in 0..<fw {
            let gx = smooth.at(x + 2, y) - smooth.at(x - 2, y), gy = smooth.at(x, y + 2) - smooth.at(x, y - 2)
            let jxx = gx.dot(gx), jyy = gy.dot(gy), jxy = gx.dot(gy)
            angle[y * fw + x] = 0.5 * atan2(2 * jxy, jxx - jyy) + .pi / 2
            strength[y * fw + x] = jxx + jyy
        }
    }
    angle = blurValues(angle, fw, fh, 2)
    var color = [V3](repeating: V3(0, 0, 0), count: fw * fh)
    var height = [Float](repeating: 0, count: fw * fh)
    // 亚麻画布 + 一层薄底色。
    let period = max(s * 0.016, 2.5)
    for y in 0..<fh {
        for x in 0..<fw {
            let fx = Float(x), fy = Float(y)
            let warp = 0.5 + 0.5 * sin(2 * .pi * fx / period), weft = 0.5 + 0.5 * sin(2 * .pi * fy / period)
            let over: Float = (Int((fx / period).rounded(.down)) + Int((fy / period).rounded(.down))) % 2 == 0 ? 1 : 0
            let linen = V3(0.78, 0.72, 0.60) * (0.84 + 0.10 * warp * over + 0.10 * weft * (1 - over) + 0.06 * fbm(fx / 6, fy / 6, 12))
            color[y * fw + x] = mix(linen, smooth.at(x, y), 0.9)
            height[y * fw + x] = 0.15 * (warp * over + weft * (1 - over))
        }
    }
    func stroke(cx: Float, cy: Float, direction: Float, length: Float, width: Float, base: V3, clip: Bool, thick: Float, id: Int) {
        let ca = cos(direction), sa = sin(direction)
        let extent = Int((length / 2 + width).rounded(.up))
        let shift = (random.next() - 0.5) * 2
        // 每道笔触带一点冷暖色偏与明度起伏。
        var paint = base + V3(0.045, 0.01, -0.045) * shift
        paint = paint * (0.96 + 0.08 * random.next())
        let x0 = max(Int(cx) - extent, 0), x1 = min(Int(cx) + extent, fw - 1)
        let y0 = max(Int(cy) - extent, 0), y1 = min(Int(cy) + extent, fh - 1)
        guard x0 <= x1, y0 <= y1 else { return }
        let bristleDensity = 1 / max(width / 7, 0.9)
        for y in y0...y1 {
            for x in x0...x1 {
                let dx = Float(x) + 0.5 - cx, dy = Float(y) + 0.5 - cy
                let u = dx * ca + dy * sa, v = -dx * sa + dy * ca
                if abs(u) > length / 2 + width * 0.5 || abs(v) > width * 0.6 { continue }
                let ragged = (valueNoise(u * 0.25, Float(id), id) - 0.5) * width * 0.18
                let across = smoothstep(width * 0.5, width * 0.30, abs(v) + ragged)
                let along = smoothstep(-length / 2 - width * 0.25, -length / 2 + width * 0.25, u)
                    * smoothstep(length / 2 + width * 0.15, length / 2 - length * 0.2, u)
                let bristle = valueNoise(v * bristleDensity * 3, Float(id) * 3.1, id + 7)
                let tail = smoothstep(length * 0.05, length / 2, u)
                var a = across * along * (1 - tail * (1 - smoothstep(0.35, 0.62, bristle)))
                let i = y * fw + x
                if clip {
                    let d = f.c[i] - base
                    a *= smoothstep(0.30, 0.12, d.dot(d).squareRoot())
                }
                a = clamp01(a * 0.97)
                if a <= 0.002 { continue }
                let pile = exp(-sq((u + length / 2 - width * 0.35) / (width * 0.45))) * 0.7
                color[i] = mix(color[i], paint * (0.90 + 0.16 * bristle), a)
                height[i] = mixf(height[i], (0.75 + 0.25 * bristle + pile) * thick * across, a)
            }
        }
    }
    let baseDirection: Float = -0.62
    let area = Float(fw * fh)
    // 粗笔铺色。
    do {
        let length = s * 0.22, width = s * 0.08
        let count = Int(area / (length * width) * 2.8)
        for k in 0..<count {
            let cx = random.next() * Float(fw), cy = random.next() * Float(fh)
            stroke(
                cx: cx, cy: cy, direction: baseDirection + (random.next() - 0.5) * 0.7,
                length: length * (0.8 + 0.4 * random.next()), width: width * (0.85 + 0.3 * random.next()),
                base: smooth.sample(cx, cy), clip: true, thick: 1.0, id: k
            )
        }
    }
    // 中笔塑形。
    do {
        let length = s * 0.12, width = s * 0.04
        let count = Int(area / (length * width) * 1.0)
        for k in 0..<count {
            let cx = random.next() * Float(fw), cy = random.next() * Float(fh)
            let i = min(Int(cy), fh - 1) * fw + min(Int(cx), fw - 1)
            let direction = strength[i] > 0.02 ? angle[i] : baseDirection + (random.next() - 0.5) * 1.0
            stroke(
                cx: cx, cy: cy, direction: direction + (random.next() - 0.5) * 0.25,
                length: length * (0.8 + 0.4 * random.next()), width: width,
                base: f.sample(cx, cy), clip: true, thick: 0.85, id: 10_000 + k
            )
        }
    }
    // 细笔沿色界勾形。
    do {
        let length = s * 0.045, width = max(s * 0.016, 1.2)
        let target = Int(area / (length * width) * 0.55)
        var placed = 0, attempts = 0
        while placed < target && attempts < target * 60 {
            attempts += 1
            let cx = random.next() * Float(fw), cy = random.next() * Float(fh)
            let i = min(Int(cy), fh - 1) * fw + min(Int(cx), fw - 1)
            let onEdge = strength[i] > 0.03
            if !onEdge && random.next() > 0.12 { continue }
            placed += 1
            let direction = onEdge ? angle[i] : baseDirection + (random.next() - 0.5) * 1.2
            stroke(
                cx: cx, cy: cy, direction: direction + (random.next() - 0.5) * 0.15,
                length: length * (0.7 + 0.6 * random.next()), width: width,
                base: f.sample(cx, cy), clip: !onEdge, thick: 0.7, id: 30_000 + placed
            )
        }
    }
    let radius = s * 0.03
    func sd(_ x: Float, _ y: Float) -> Float { roundedRectDistance(x, y, l.cx, l.cy, l.hw, l.hh, radius) }
    let mask = shapeMask(l, sd)
    dropShadow(&out, mask: mask, blur: Int(s * 0.025), offset: Int(s * 0.02), opacity: 0.30)
    let relief = blurValues(height, fw, fh, 1)
    let light = V3(-0.5, -0.7, 0.8).normalized
    let grazing = V3(-0.6, -0.75, 0.28).normalized
    let ox = Int(l.ox), oy = Int(l.oy)
    for y in 0..<l.h {
        for x in 0..<l.w {
            let i = y * l.w + x
            guard mask[i] > 0 else { continue }
            let lx = min(max(x - ox, 1), fw - 2), ly = min(max(y - oy, 1), fh - 2)
            let j = ly * fw + lx
            // 颜料厚度起伏受光：迎光面提亮、背光面压暗，凸起的笔脊带一点高光。
            let normal = V3(-(relief[j + 1] - relief[j - 1]) * 1.8, -(relief[j + fw] - relief[j - fw]) * 1.8, 1).normalized
            var col = color[j] * (0.72 + 0.28 * normal.dot(light) / light.z)
            col = col + V3(1, 0.97, 0.9) * (pow(max(normal.dot(grazing), 0), 8) * 0.55)
            out.over(i, col.clamped, mask[i])
        }
    }
    return out
}
