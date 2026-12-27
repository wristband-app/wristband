import CoreLocation
import SwiftUI

@MainActor
@Observable
private final class LocationPermission: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private(set) var access: ExploreLocationAccess
    private(set) var requesting = false

    override init() {
        access = ExploreLocationAccess(manager.authorizationStatus)
        super.init()
        manager.delegate = self
    }

    func request() {
        guard !requesting, access == .notDetermined else { return }
        requesting = true
        manager.requestWhenInUseAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            access = ExploreLocationAccess(self.manager.authorizationStatus)
            if access != .notDetermined { requesting = false }
        }
    }
}

struct LocationStepView: View {
    let onBack: () -> Void
    let onDone: () -> Void
    @State private var permission = LocationPermission()

    var body: some View {
        VStack(spacing: 0) {
            OnboardingProgressDots(
                current: OnboardingStep.location.progressPosition ?? 6,
                total: OnboardingProgress.totalSteps,
                leading: {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .wbType(.title)
                            .fontWeight(.semibold)
                            .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                    .accessibilityHint("Returns to find friends")
                },
                trailing: { OnboardingDotsPlaceholder() }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Find shows nearby.")
                        .wbType(.largeTitle)
                        .accessibilityAddTraits(.isHeader)
                    Text(explanation)
                        .wbType(.introBody)
                        .foregroundStyle(Color.wbInkMuted)
                    Label("You can always browse the map by city.", systemImage: "map")
                        .wbType(.body)
                        .padding(Spacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.wbFill, in: RoundedRectangle(cornerRadius: Radius.hero))
                        .padding(.top, Spacing.sm)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
            }
        }
        .foregroundStyle(Color.wbInk)
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .onChange(of: permission.requesting) { wasRequesting, requesting in
            if wasRequesting && !requesting { onDone() }
        }
    }

    /// Pinned like the other onboarding steps' actions.
    private var bottomBar: some View {
        VStack(spacing: 0) {
            if permission.access == .notDetermined {
                Button("Use my location") { permission.request() }
                    .buttonStyle(.wbInk)
                    .disabled(permission.requesting)
                    .accessibilityHint("Asks iOS for location access while using Wristband")
                Button(action: onDone) {
                    Text("Not now")
                        .wbType(.linkRow)
                        .foregroundStyle(Color.wbInk)
                        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Button("Continue", action: onDone).buttonStyle(.wbInk)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(Color.wbPaper)
    }

    private var explanation: String {
        switch permission.access {
        case .notDetermined:
            "Use your location while you’re in Wristband to see concerts near you and how far they are."
        case .allowed:
            "Location is on. Explore can show nearby concerts and distances."
        case .denied:
            "Location is off. You can turn it on later in Settings."
        }
    }
}

#Preview("Location · AX5") {
    LocationStepView(onBack: {}, onDone: {})
        .dynamicTypeSize(.accessibility5)
}
