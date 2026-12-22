import MarginCore
import SwiftUI

extension MarkKind {
    /// Highlighter colours, tuned so text stays readable over them in light and dark.
    var ink: UIColor {
        UIColor { t in
            let dark = t.userInterfaceStyle == .dark
            return switch self {
            case .key: dark ? UIColor(red: 0.48, green: 0.39, blue: 0.05, alpha: 1) : UIColor(red: 1.0, green: 0.90, blue: 0.40, alpha: 1)
            case .evidence: dark ? UIColor(red: 0.10, green: 0.40, blue: 0.25, alpha: 1) : UIColor(red: 0.68, green: 0.92, blue: 0.70, alpha: 1)
            case .question: dark ? UIColor(red: 0.12, green: 0.34, blue: 0.56, alpha: 1) : UIColor(red: 0.68, green: 0.86, blue: 1.0, alpha: 1)
            case .disagree: dark ? UIColor(red: 0.52, green: 0.20, blue: 0.30, alpha: 1) : UIColor(red: 1.0, green: 0.76, blue: 0.80, alpha: 1)
            }
        }
    }
    var color: Color { Color(uiColor: ink) }
}

extension Paper {
    var background: UIColor {
        self == .system ? .systemBackground : UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.13, green: 0.11, blue: 0.09, alpha: 1) : UIColor(red: 0.97, green: 0.93, blue: 0.85, alpha: 1) }
    }
}
