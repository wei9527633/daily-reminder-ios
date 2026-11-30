import SwiftUI

/// 分类配色：每个分类一个主色，列表卡片、筛选 chip、图标底色共用。
extension ReminderCategory {
    var accentColor: Color {
        switch self {
        case .todo: return .blue
        case .schedule: return .purple
        case .pickup: return .orange
        case .ticket: return .pink
        case .expense: return .teal
        case .note: return .green
        }
    }

    var emptyTitle: String {
        switch self {
        case .todo: return "还没有待办"
        case .schedule: return "还没有日程"
        case .pickup: return "没有待取件"
        case .ticket: return "还没有票务"
        case .expense: return "还没有记账"
        case .note: return "还没有笔记"
        }
    }

    var emptyHint: String {
        switch self {
        case .todo: return "试试快速记录：明天下午3点交报告"
        case .schedule: return "试试快速记录：周五晚上8点看电影"
        case .pickup: return "试试快速记录：快递取件码 123456"
        case .ticket: return "试试快速记录：明天高铁 G123 5车12号"
        case .expense: return "试试快速记录：午饭花了38元"
        case .note: return "试试快速记录：记一下这个想法"
        }
    }
}

/// 列表卡片的统一外观：大圆角 + 细边框 + 轻阴影，深色模式走语义色。
struct CardBackground: ViewModifier {
    var accent: Color? = nil

    func body(content: Content) -> some View {
        content
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(accent?.opacity(0.35) ?? Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
    }
}

extension View {
    func cardStyle(accent: Color? = nil) -> some View {
        modifier(CardBackground(accent: accent))
    }
}

/// 动态背景：分组底色上叠一层缓慢流动的柔和渐变（设置里可关）。深色模式自动变暗（低透明度粉彩）。
struct DynamicBackground: View {
    @AppStorage(AppSettings.dynamicBackgroundKey) private var enabled = true
    @State private var animate = false

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
            if enabled {
                LinearGradient(
                    colors: [
                        Color.pink.opacity(0.16),
                        Color.orange.opacity(0.10),
                        Color.blue.opacity(0.12),
                        Color.purple.opacity(0.10),
                    ],
                    startPoint: animate ? .topLeading : .bottomLeading,
                    endPoint: animate ? .bottomTrailing : .topTrailing
                )
                .animation(.easeInOut(duration: 14).repeatForever(autoreverses: true), value: animate)
                .onAppear { animate = true }
            }
        }
        .ignoresSafeArea()
    }
}

/// 完成特效：轻量五彩纸屑，出现后自动下落消散（约 1.2 秒，由调用方移除）。
struct ConfettiView: View {
    @State private var animate = false

    private struct Piece: Identifiable {
        let id = UUID()
        let x: CGFloat
        let delay: Double
        let color: Color
        let rotation: Double
        let width: CGFloat
    }

    private let pieces: [Piece] = (0..<36).map { _ in
        Piece(
            x: CGFloat.random(in: -170...170),
            delay: Double.random(in: 0...0.25),
            color: [.red, .orange, .yellow, .green, .blue, .purple, .pink].randomElement() ?? .blue,
            rotation: Double.random(in: -220...220),
            width: CGFloat.random(in: 6...10)
        )
    }

    var body: some View {
        ZStack {
            ForEach(pieces) { piece in
                RoundedRectangle(cornerRadius: 2)
                    .fill(piece.color)
                    .frame(width: piece.width, height: piece.width * 0.45)
                    .rotationEffect(.degrees(animate ? piece.rotation : 0))
                    .offset(x: piece.x, y: animate ? 320 : -320)
                    .opacity(animate ? 0 : 1)
                    .animation(.easeIn(duration: 1.15).delay(piece.delay), value: animate)
            }
        }
        .allowsHitTesting(false)
        .onAppear { animate = true }
    }
}
