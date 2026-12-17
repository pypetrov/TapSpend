import SwiftUI

/// The guide on its own screen, for Settings and the Home reminder. Onboarding embeds
/// `AutomationGuideView` inside its own step layout instead.
struct AutomationGuideScreen: View {
    let model: AutomationGuideModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("onboarding.automation.message")
                    .foregroundStyle(.secondary)
                AutomationGuideView(model: model)
            }
            .padding()
        }
        .navigationTitle("automation.guide.title")
        .navigationBarTitleDisplayMode(.inline)
    }
}
