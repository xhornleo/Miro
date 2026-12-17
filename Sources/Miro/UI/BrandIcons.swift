import AppKit
import SwiftUI

enum BrandIcons {
    /// 绘制极简锐利的 Retina 双圆交叠（左实右空）Miro 状态栏模板图标，自动适配浅色/深色菜单栏
    static func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let r: CGFloat = 4.6
            let leftCenter = CGPoint(x: 6.7, y: 9.0)
            let rightCenter = CGPoint(x: 11.3, y: 9.0)

            let leftCircle = CGPath(
                ellipseIn: CGRect(x: leftCenter.x - r, y: leftCenter.y - r, width: r * 2, height: r * 2),
                transform: nil
            )
            let rightCircle = CGPath(
                ellipseIn: CGRect(x: rightCenter.x - r, y: rightCenter.y - r, width: r * 2, height: r * 2),
                transform: nil
            )

            // 左圆实心（带轻微镂空让交叠月牙在 18px 下极其清晰高级）
            ctx.saveGState()
            ctx.addPath(leftCircle)
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.92).cgColor)
            ctx.fillPath()
            ctx.restoreGState()

            // 右圆内部轻微透明擦除交叠边界，突出双镜叠影
            ctx.saveGState()
            ctx.addPath(rightCircle)
            ctx.setBlendMode(.clear)
            ctx.fillPath()
            ctx.restoreGState()

            // 在交叠区绘制极淡半透明月牙填充，体现镜面交汇
            ctx.saveGState()
            ctx.addPath(leftCircle)
            ctx.clip()
            ctx.addPath(rightCircle)
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.28).cgColor)
            ctx.fillPath()
            ctx.restoreGState()

            // 右圆锐利外环描边
            ctx.saveGState()
            ctx.addPath(rightCircle)
            ctx.setLineWidth(1.5)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.strokePath()
            ctx.restoreGState()

            return true
        }
        image.isTemplate = true
        return image
    }
}

/// SwiftUI 版 Miro 双圆交叠液态透镜品牌图腾（与 App 图标、状态栏图标一脉相承）
struct MiroLensMark: View {
    var primaryColor: Color
    var secondaryColor: Color
    var size: CGFloat = 18

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let diameter = size * 0.60
        let offset = size * 0.16

        ZStack {
            // 左圆镜：主题液态染色
            Circle()
                .fill(
                    LinearGradient(
                        colors: [primaryColor, secondaryColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: diameter, height: diameter)
                .offset(x: -offset)

            // 右圆镜：通透液态玻璃透镜
            Circle()
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.78), Color.white.opacity(0.26)]
                            : [Color.white.opacity(0.92), Color.white.opacity(0.45)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.78) : Color.black.opacity(0.14),
                            lineWidth: max(0.75, size * 0.048)
                        )
                )
                .frame(width: diameter, height: diameter)
                .offset(x: offset)
        }
        .frame(width: size, height: size)
    }
}
