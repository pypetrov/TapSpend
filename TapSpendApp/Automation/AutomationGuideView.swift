import SwiftUI

/// The Automation Guide: the numbered instructions, the notes and the Open Shortcuts button. One view
/// used by onboarding and by Settings, so both always show the same instructions (requirement 5.6).
struct AutomationGuideView: View {
    let model: AutomationGuideModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(AutomationGuideStep.allCases) { step in
                AutomationGuideStepRow(step: step)
            }
            notes
            openShortcutsButton
            if model.openFailed {
                Text("automation.open.failed")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("automation.openFailed")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A real container, so the row and button identifiers below are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("automation.guide")
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(AutomationGuideNote.allCases) { note in
                AutomationGuideNoteRow(note: note)
            }
            AutomationGuideAdvancedNote()
        }
    }
    private var openShortcutsButton: some View {
        Button {
            Task { await model.openShortcuts() }
        } label: {
            Label("automation.open.button", systemImage: "arrow.up.forward.app")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityIdentifier("automation.openShortcuts")
    }
}

/// One numbered instruction, read by VoiceOver as a single item.
private struct AutomationGuideStepRow: View {
    let step: AutomationGuideStep

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(step.number)")
                .font(.headline)
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title).font(.headline)
                Text(step.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("automation.step.\(step.rawValue)")
    }
}
