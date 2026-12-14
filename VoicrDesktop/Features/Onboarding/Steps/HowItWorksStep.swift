import SwiftUI

/// Step 2 — what the app actually does, one tab per tool.
///
/// Tabs rather than three screens: the three tools are the *same* gesture with a
/// different modifier (or, for the writing assistant, a different starting point),
/// so showing them side by side is what makes the "three in one" claim concrete.
struct HowItWorksStep: View {
    @ObservedObject var model: OnboardingModel

    @State private var tool: Tool = .dictation

    enum Tool: Hashable {
        case dictation
        case notes
        case writingAssistant
    }

    private static let tabs: [(tab: Tool, titleKey: String)] = [
        (.dictation, "onboarding_tool_dictation"),
        (.notes, "onboarding_tool_notes"),
        (.writingAssistant, "onboarding_tool_writing"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                titleKey: "onboarding_how_title",
                subtitleKey: "onboarding_how_subtitle"
            )

            Color.clear.frame(height: 24)

            OnboardingTabBar(tabs: Self.tabs, selection: $tool)

            Color.clear.frame(height: 20)

            HStack(alignment: .top, spacing: 20) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, entry in
                    OnboardingNumberedCard(
                        number: index + 1,
                        title: entry.title,
                        detail: entry.detail
                    )
                }
            }
            // Cards swap in place when the tab changes rather than the row
            // resizing under the pointer.
            .animation(.easeOut(duration: 0.15), value: tool)

            Spacer(minLength: 0)

            OnboardingFooter(
                onBack: { model.goBack() },
                primaryTitleKey: "onboarding_continue",
                onPrimary: { model.advance() }
            )
        }
    }

    /// The three cards for the selected tool. Only the last card differs between
    /// dictation and notes — where the text ends up — which is exactly the thing
    /// users need to know to tell them apart.
    private var steps: [(title: String, detail: String)] {
        switch tool {
        case .dictation:
            [
                (String(localized: "onboarding_how_dictation_1_title"),
                 String(localized: "onboarding_how_dictation_1_detail")),
                (String(localized: "onboarding_how_speak_title"),
                 String(localized: "onboarding_how_dictation_2_detail")),
                (String(localized: "onboarding_how_release_title"),
                 String(localized: "onboarding_how_dictation_3_detail")),
            ]
        case .notes:
            [
                (String(localized: "onboarding_how_notes_1_title"),
                 String(localized: "onboarding_how_notes_1_detail")),
                (String(localized: "onboarding_how_speak_title"),
                 String(localized: "onboarding_how_notes_2_detail")),
                (String(localized: "onboarding_how_release_title"),
                 String(localized: "onboarding_how_notes_3_detail")),
            ]
        case .writingAssistant:
            [
                (String(localized: "onboarding_how_writing_1_title"),
                 String(localized: "onboarding_how_writing_1_detail")),
                (String(localized: "onboarding_how_writing_2_title"),
                 String(localized: "onboarding_how_writing_2_detail")),
                (String(localized: "onboarding_how_writing_3_title"),
                 String(localized: "onboarding_how_writing_3_detail")),
            ]
        }
    }
}
