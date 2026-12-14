import SwiftUI

/// Applies Liquid Glass on macOS 26+, falls back to material + stroke + shadow on older versions.
struct GlassBackgroundModifier: ViewModifier {
    var cornerRadius: CGFloat = 12
    var material: Material = .ultraThickMaterial

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 0.5)
                )
        } else {
            content
                .background(material, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(Color.primary.opacity(0.15), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
        }
    }
}
