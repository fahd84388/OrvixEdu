import SwiftUI

struct AppTheme {
    let isDark: Bool
    let accent: Color

    var background: Color {
        isDark ? Color(hex: "#0b1220") : Color(hex: "#f1f5f9")
    }

    var surface: Color {
        isDark ? Color(hex: "#111a2e") : Color.white
    }

    var surfaceElevated: Color {
        isDark ? Color(hex: "#18233d") : Color(hex: "#f8fafc")
    }

    var textPrimary: Color {
        isDark ? Color(hex: "#f8fafc") : Color(hex: "#0f172a")
    }

    var textSecondary: Color {
        isDark ? Color(hex: "#94a3b8") : Color(hex: "#64748b")
    }

    var border: Color {
        isDark ? Color(hex: "#94a3b8").opacity(0.16) : Color(hex: "#0f172a").opacity(0.08)
    }

    var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accent.opacity(0.75)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 59, 130, 246)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
