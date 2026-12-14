import SwiftUI
import SwiftData

struct HowToUseView: View {
    @Query private var settingsArray: [AppSettings]

    private var snippetsEnabled: Bool {
        settingsArray.first?.snippetsEnabled ?? true
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {

                // Header
                VStack(spacing: 8) {
                    Text("how_to_use_title")
                        .font(.system(size: 22, weight: .semibold))
                    Text("how_to_use_subtitle")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
                .padding(.bottom, 8)

                // 1. Dictation
                GuideCard(
                    icon: "waveform",
                    iconColor: .blue,
                    title: String(localized: "guide_dictation_title"),
                    steps: [
                        GuideStep(
                            key: "fn",
                            keyIcon: "globe",
                            label: String(localized: "guide_dictation_step_label"),
                            description: String(localized: "guide_dictation_step_description")
                        )
                    ],
                    tips: [
                        String(localized: "guide_dictation_tip_1"),
                        String(localized: "guide_dictation_tip_2")
                    ]
                )

                // 2. Notes
                GuideCard(
                    icon: "note.text",
                    iconColor: .orange,
                    title: String(localized: "guide_notes_title"),
                    steps: [
                        GuideStep(
                            key: "fn",
                            keyIcon: "globe",
                            label: String(localized: "guide_notes_step_label"),
                            description: String(localized: "guide_notes_step_description")
                        )
                    ],
                    tips: [
                        String(localized: "guide_notes_tip_1"),
                        String(localized: "guide_notes_tip_2")
                    ]
                )

                // 3. Translation
                GuideCard(
                    icon: "globe",
                    iconColor: .green,
                    title: String(localized: "guide_translation_title"),
                    steps: [
                        GuideStep(
                            key: nil,
                            keyIcon: nil,
                            label: String(localized: "guide_translation_step_label"),
                            description: String(localized: "guide_translation_step_description")
                        )
                    ],
                    tips: [
                        String(localized: "guide_translation_tip_1"),
                        String(localized: "guide_translation_tip_2")
                    ]
                )

                // 4. Writing Assistant
                GuideCard(
                    icon: "pencil.and.outline",
                    iconColor: .purple,
                    title: String(localized: "guide_writing_title"),
                    steps: [
                        GuideStep(
                            key: "⌥",
                            keyIcon: nil,
                            label: String(localized: "guide_writing_step_label"),
                            description: String(localized: "guide_writing_step_description")
                        )
                    ],
                    tips: [
                        String(localized: "guide_writing_tip_1"),
                        String(localized: "guide_writing_tip_2")
                    ]
                )

                // 5. Snippets
                GuideCard(
                    icon: "text.append",
                    iconColor: .indigo,
                    title: String(localized: "guide_snippets_title"),
                    disabledNotice: snippetsEnabled ? nil : DisabledNotice(
                        title: String(localized: "snippets_disabled_title"),
                        description: String(localized: "snippets_disabled_description")
                    ),
                    steps: [
                        GuideStep(
                            key: nil,
                            keyIcon: nil,
                            label: String(localized: "guide_snippets_step_label"),
                            description: String(localized: "guide_snippets_step_description")
                        )
                    ],
                    tips: [
                        String(localized: "guide_snippets_tip_1"),
                        String(localized: "guide_snippets_tip_2")
                    ]
                )

                Spacer(minLength: 20)
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(String(localized: "how_to_use"))
    }
}

// MARK: - Guide Card

private struct DisabledNotice {
    let title: String
    let description: String
}

private struct GuideCard: View {
    let icon: String
    let iconColor: Color
    let title: String
    var disabledNotice: DisabledNotice? = nil
    let steps: [GuideStep]
    let tips: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(iconColor)
                    )

                Text(title)
                    .font(.system(size: 15, weight: .semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider()

            if let notice = disabledNotice {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.title)
                            .font(.system(size: 13, weight: .medium))
                        Text(notice.description)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.10))

                Divider()
            }

            // Steps
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                VStack(alignment: .leading, spacing: 10) {
                    // Keycap + label
                    HStack(spacing: 10) {
                        if let key = step.key {
                            MiniKeycap(text: key, icon: step.keyIcon)
                        }

                        Text(step.label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    Text(step.description)
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            // Tips
            if !tips.isEmpty {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(tips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "lightbulb")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                                .padding(.top, 2)

                            Text(tip)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        )
    }
}

// MARK: - Mini Keycap

private struct MiniKeycap: View {
    let text: String
    let icon: String?

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(nsColor: .controlBackgroundColor),
                            Color(nsColor: .controlBackgroundColor).opacity(0.8)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }
}

// MARK: - Guide Step Model

private struct GuideStep {
    let key: String?
    let keyIcon: String?
    let label: String
    let description: String
}

#Preview {
    HowToUseView()
}
