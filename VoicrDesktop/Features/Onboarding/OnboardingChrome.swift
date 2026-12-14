import SwiftUI

// MARK: - Progress bar

/// Progress across the top of the wizard: a track with one marker per step, the
/// current one enlarged and ringed.
///
/// Replaces both an earlier left sidebar and a "STEP n OF 8" caption — at eight
/// steps a line of markers reads faster than either, and it needs no localization.
struct OnboardingProgressBar: View {
    let total: Int
    /// 1-based index of the step being shown.
    let current: Int

    private let dot: CGFloat = 12
    private let currentDot: CGFloat = 16
    private let trackHeight: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            // Markers are inset by half the largest dot so the first and last sit
            // fully inside the track rather than overhanging its ends.
            let first = currentDot / 2
            let last = max(first, geometry.size.width - currentDot / 2)
            let spacing = total > 1 ? (last - first) / CGFloat(total - 1) : 0
            let currentX = first + CGFloat(max(0, current - 1)) * spacing

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: max(trackHeight, currentX), height: trackHeight)

                ForEach(1...max(1, total), id: \.self) { step in
                    let size = step == current ? currentDot : dot
                    marker(step: step, size: size)
                        .offset(x: first + CGFloat(step - 1) * spacing - size / 2)
                }
            }
            .frame(height: currentDot)
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: currentDot)
        .animation(.easeOut(duration: 0.2), value: current)
    }

    private func marker(step: Int, size: CGFloat) -> some View {
        ZStack {
            // Opaque base first: an upcoming marker is a translucent grey, and without
            // this the track ran visibly straight through the middle of every dot.
            Circle().fill(Color(nsColor: .windowBackgroundColor))
            Circle().fill(step <= current ? Color.accentColor : Color.primary.opacity(0.18))
        }
        .frame(width: size, height: size)
        .overlay {
            if step == current {
                // Ring in the window colour, so the active marker reads as lifted off
                // the filled track in both light and dark mode.
                Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 3)
            }
        }
    }
}

// MARK: - Footer

/// Back / primary action row, pinned to the bottom of every step.
struct OnboardingFooter: View {
    var onBack: (() -> Void)?
    var primaryTitleKey: String
    var primarySymbol: String? = nil
    var isPrimaryDisabled = false
    var onPrimary: () -> Void
    /// A quiet text button beside the primary action — the AI step's "Skip for now".
    var skipTitleKey: String?
    var onSkip: (() -> Void)?

    var body: some View {
        // Stock AppKit controls at their natural size. The design draws 46pt pills
        // with a 12pt radius, but hand-sizing a button gives it neither the system's
        // corner radius nor its focus ring — on macOS the standard control is the
        // right answer, and `.large` is the size sheets and wizards use.
        HStack(spacing: 12) {
            Spacer(minLength: 0)

            if let skipTitleKey, let onSkip {
                Button(String(localizedKey: skipTitleKey), action: onSkip)
                    .buttonStyle(.link)
                    .controlSize(.large)
            }

            if let onBack {
                Button(String(localized: "onboarding_back"), action: onBack)
                    .controlSize(.large)
            }

            Button(action: onPrimary) {
                HStack(spacing: 5) {
                    Text(String(localizedKey: primaryTitleKey))
                    if let primarySymbol {
                        Image(systemName: primarySymbol)
                            .font(.system(size: 10, weight: .bold))
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            // Return advances the wizard, as it would in a sheet.
            .keyboardShortcut(.defaultAction)
            .disabled(isPrimaryDisabled)
        }
    }
}

// MARK: - Shared step pieces

/// Left-aligned title + subtitle, used by every step except Welcome and All set.
struct OnboardingHeader: View {
    var symbol: String?
    let titleKey: String
    let subtitleKey: String

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            if let symbol {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.accentColor.opacity(0.10))
                    Image(systemName: symbol)
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                }
                .frame(width: 72, height: 72)
            }

            VStack(alignment: .leading, spacing: 9) {
                // Steps with an icon carry a slightly smaller title, matching the
                // design — the icon already supplies the visual weight.
                Text(String(localizedKey: titleKey))
                    .font(.system(size: symbol == nil ? 26 : 24, weight: .bold))
                Text(String(localizedKey: subtitleKey))
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, symbol == nil ? 0 : 8)

            Spacer(minLength: 0)
        }
    }
}

/// Small uppercase section label.
struct OnboardingSectionLabel: View {
    let key: String

    var body: some View {
        Text(String(localizedKey: key).uppercased())
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .kerning(0.4)
    }
}

// MARK: - Tab bar

/// Pill segmented control. Used by the How-it-works step to show one flow per
/// tool without tripling the number of steps.
struct OnboardingTabBar<Tab: Hashable>: View {
    let tabs: [(tab: Tab, titleKey: String)]
    @Binding var selection: Tab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.tab) { entry in
                let isSelected = entry.tab == selection
                Button {
                    selection = entry.tab
                } label: {
                    Text(String(localizedKey: entry.titleKey))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}

// MARK: - Cards

/// Numbered step card — the 1 / 2 / 3 row on the How-it-works step.
struct OnboardingNumberedCard: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Circle().fill(Color.accentColor.opacity(0.10))
                Text(verbatim: "\(number)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 44, height: 44)

            Spacer(minLength: 26)

            Text(verbatim: title)
                .font(.system(size: 18, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 10)

            Text(verbatim: detail)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 190)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

/// Selectable card used by the engine pickers. Radio dot, title, detail, optional
/// trailing accessory.
struct OnboardingChoiceCard<Trailing: View>: View {
    let title: String
    let detail: String
    let isSelected: Bool
    var isDisabled = false
    let action: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        Button {
            guard !isDisabled else { return }
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected && !isDisabled ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isSelected && !isDisabled ? Color.accentColor : Color.secondary.opacity(0.6))

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(verbatim: detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)
                trailing()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected && !isDisabled ? Color.accentColor.opacity(0.08) : Color.primary.opacity(0.04))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected && !isDisabled ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .opacity(isDisabled ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

extension OnboardingChoiceCard where Trailing == EmptyView {
    init(title: String, detail: String, isSelected: Bool, isDisabled: Bool = false, action: @escaping () -> Void) {
        self.init(
            title: title,
            detail: detail,
            isSelected: isSelected,
            isDisabled: isDisabled,
            action: action,
            trailing: { EmptyView() }
        )
    }
}

/// Green tick + copy, for a satisfied requirement.
struct OnboardingSuccessCard: View {
    let titleKey: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(Color.green)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(String(localizedKey: titleKey))
                    .font(.system(size: 14, weight: .semibold))
                Text(verbatim: detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Orange warning row, for a blocked or degraded state.
struct OnboardingWarningRow: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            Text(verbatim: message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Neutral guidance for a trade-off the user should understand before choosing.
/// Unlike `OnboardingWarningRow`, this does not imply that the option is broken
/// or unsafe — local AI quality naturally varies by task, language and model.
struct OnboardingInfoRow: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Color.accentColor)
            Text(verbatim: message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A permission row: 708×78 card with a label pair on the left and a control on
/// the right. Both permission steps use it, so "Microphone / Required for
/// dictation / Enable" and "Accessibility / Grant in System Settings / Open
/// Settings" stay identical in everything but their words.
struct OnboardingPermissionRow<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.system(size: 16, weight: .semibold))
                Text(verbatim: subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            trailing()
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 78)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

/// Dot + sentence, used for the privacy note and the capability bullets.
struct OnboardingBullet: View {
    let text: String
    var isEmphasised = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle()
                .fill(isEmphasised ? Color.accentColor.opacity(0.35) : Color.accentColor)
                .frame(width: isEmphasised ? 16 : 8, height: isEmphasised ? 16 : 8)
                // Nudge onto the text's optical centre rather than its baseline.
                .alignmentGuide(.firstTextBaseline) { $0.height - 2 }
            Text(verbatim: text)
                .font(.system(size: isEmphasised ? 14 : 15))
                .foregroundStyle(isEmphasised ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// A large engine card: icon tile, name, badge, description and a meta line, with
/// the selection radio in the top-right. Used for the transcription engine choice.
struct OnboardingEngineCard: View {
    let glyph: String
    let name: String
    let badge: String
    /// Badge colour. Orange marks a path that exists but can't run right now — the
    /// card stays selectable so tapping it can explain why.
    var badgeTint: Color = .accentColor
    let detail: String
    let meta: String
    let isSelected: Bool
    var isDisabled = false
    /// The AI step fits three cards across, so they run slightly taller than the
    /// two-up transcription cards.
    var height: CGFloat = 268
    let action: () -> Void

    var body: some View {
        Button(action: { if !isDisabled { action() } }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                        Image(systemName: glyph)
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 46, height: 46)

                    Spacer(minLength: 0)

                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 19))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
                }

                Spacer(minLength: 16)

                Text(verbatim: name)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 12)

                Text(verbatim: badge.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .kerning(0.5)
                    .foregroundStyle(badgeTint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(badgeTint.opacity(0.12)))

                Spacer(minLength: 16)

                Text(verbatim: detail)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 12)

                Text(verbatim: meta)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.07) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .contentShape(Rectangle())
            .opacity(isDisabled ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

/// A small capsule of hardware context, e.g. "This Mac · 16 GB · Apple Silicon".
struct OnboardingHardwareChip: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
    }
}

/// Section label above a full-width control, as the configure screens use.
struct OnboardingFieldLabel: View {
    let text: String

    var body: some View {
        Text(verbatim: text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .kerning(0.4)
    }
}

/// Quiet footnote under a list.
struct OnboardingFootnote: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
