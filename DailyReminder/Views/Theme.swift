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

/// 列表卡片的统一外观：圆角 + 细边框 + 轻阴影，深色模式走语义色。
struct CardBackground: ViewModifier {
    var accent: Color? = nil

    func body(content: Content) -> some View {
        content
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(accent?.opacity(0.35) ?? Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 1)
    }
}

extension View {
    func cardStyle(accent: Color? = nil) -> some View {
        modifier(CardBackground(accent: accent))
    }
}
