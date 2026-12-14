import SwiftUI
import AppKit

/// Root view of the dictation panel. One card whose content cross-fades between
/// states while its height animates; the window itself is resized by
/// `ToastManager` from `onHeightChange`.
struct DictationPanelView: View {
    @ObservedObject var viewModel: DictationPanelViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showCopied = false

    static let width: CGFloat = 380
    private let cornerRadius: CGFloat = 16

    var body: some View {
        card
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                viewModel.onHeightChange?(height)
            }
            // The window can be briefly taller than the card while shrinking;
            // pin the card to the top so it never jumps.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var card: some View {
        content
            .padding(14)
            .frame(width: Self.width, alignment: .leading)
            .modifier(GlassBackgroundModifier(cornerRadius: cornerRadius, material: .ultraThinMaterial))
            .fixedSize(horizontal: false, vertical: true)
            .onHover { hovering in
                viewModel.isHovered = hovering
            }
    }

    @ViewBuilder
    private var content: some View {
        Group {
            switch viewModel.state {
            case .listening(let isNote):
                listening(isNote: isNote)
            case .transcribing:
                transcribing
            case .polishing(let raw):
                polishing(raw: raw)
            case .final(let mode):
                final(mode: mode)
            case .message(let text, let isError):
                message(text: text, isError: isError)
            }
        }
        .transition(.opacity)
    }

    // MARK: - States

    private func listening(isNote: Bool) -> some View {
        let tint: Color = isNote ? .purple : .red
        return HStack(spacing: 10) {
            PulsingDot(color: tint)
            Text(isNote ? String(localized: "panel_recording_note") : String(localized: "panel_listening"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            WaveformBars(levels: viewModel.levels.samples, color: tint.opacity(0.85))
                .frame(width: 96, height: 22)
            ElapsedTimeText(since: viewModel.listeningStartedAt)
                .frame(minWidth: 34, alignment: .trailing)
        }
    }

    private var transcribing: some View {
        VStack(alignment: .leading, spacing: 10) {
            statusHeader(String(localized: "panel_transcribing"), systemImage: "waveform")
            ShimmerPlaceholderLines(active: !reduceMotion)
        }
    }

    private func polishing(raw: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            statusHeader(String(localized: "panel_polishing"), systemImage: "sparkles")
            Divider()
                .background(Color.primary.opacity(0.15))
            ScrollView {
                Text(raw)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .shimmering(active: !reduceMotion)
            }
            .frame(maxHeight: 300)
        }
    }

    private func final(mode: ToastMode) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(header(for: mode))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer()

                Button(action: { copy(text(for: mode)) }) {
                    HStack(spacing: 4) {
                        Image(systemName: showCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .medium))
                        Text(showCopied ? String(localized: "copied") : String(localized: "copy"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(showCopied ? .green : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Capsule())
                    .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .opacity(viewModel.isHovered ? 1 : 0)

                Button(action: { viewModel.close() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .opacity(viewModel.isHovered ? 1 : 0)
            }

            Divider()
                .background(Color.primary.opacity(0.15))

            ScrollView {
                Text(text(for: mode))
                    .font(.system(size: 13))
                    .foregroundColor(.primary.opacity(0.85))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
        }
    }

    private func message(text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "waveform.slash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isError ? Color.orange : Color.secondary)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Helpers

    private func statusHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .pulsing(active: !reduceMotion)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }

    private func header(for mode: ToastMode) -> String {
        switch mode {
        case .copied:
            return "Voicr"
        case .notCopied:
            return String(localized: "transcription_complete")
        case .noteSaved:
            return String(localized: "note_saved")
        }
    }

    private func text(for mode: ToastMode) -> String {
        switch mode {
        case .copied(let text), .notCopied(let text), .noteSaved(let text):
            return text
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        withAnimation(.easeInOut(duration: 0.2)) {
            showCopied = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeInOut(duration: 0.2)) {
                showCopied = false
            }
        }
    }
}
