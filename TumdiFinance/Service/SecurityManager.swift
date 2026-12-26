import SwiftUI
import UIKit
import LocalAuthentication
import Combine

/// Face ID lock. The lock screen lives in its own window so that it also covers open sheets.
@MainActor
final class SecurityManager: ObservableObject {
    static let enabledKey = "faceIDLockEnabled"

    @Published private(set) var needsUnlock = UserDefaults.standard.bool(forKey: SecurityManager.enabledKey)
    @Published private(set) var message: String?

    private var lockWindow: UIWindow?
    private var isAuthenticating = false
    private var didAutoPrompt = false

    private var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }

    func didEnterBackground() {
        guard isEnabled else { return }
        needsUnlock = true
        didAutoPrompt = false
        showShield()
    }

    /// Hides balances from the app switcher. The Face ID prompt itself also makes the app inactive.
    func willResignActive() {
        if isEnabled && !isAuthenticating { showShield() }
    }

    func didBecomeActive() {
        guard isEnabled, needsUnlock else {
            hideShield()
            return
        }
        showShield()
        if !didAutoPrompt {
            didAutoPrompt = true
            Task { await unlock() }
        }
    }

    func unlock() async {
        if await authenticate(reason: "Unlock to view your financial data.") {
            needsUnlock = false
            hideShield()
        }
    }

    /// Returns true when the owner was verified with Face ID, or the device passcode as fallback.
    func authenticate(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }

        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            message = "Set up a device passcode to use the lock."
            // Without a passcode there is nothing to check against, so do not trap the user.
            return (error as? LAError)?.code == .passcodeNotSet
        }
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            message = nil
            return ok
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    private func showShield() {
        guard lockWindow == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: LockScreenView(manager: self))
        switch UserDefaults.standard.string(forKey: "appColorSchemePreference") {
        case "light": window.overrideUserInterfaceStyle = .light
        case "dark": window.overrideUserInterfaceStyle = .dark
        default: break
        }
        window.isHidden = false
        lockWindow = window
    }

    private func hideShield() {
        lockWindow?.isHidden = true
        lockWindow = nil
    }
}

struct LockScreenView: View {
    @ObservedObject var manager: SecurityManager

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "faceid")
                .font(.largeTitle)
            Text("MoneyPsychology Locked")
                .font(.headline)
            if let message = manager.message {
                Text(message)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            Button("Unlock") {
                Task { await manager.unlock() }
            }
            .buttonStyle(.borderedProminent)
            .tint(SleekBluePalette.royalBlue)
            .foregroundStyle(SleekBluePalette.softSkyTint)
        }
        .foregroundStyle(SleekBluePalette.darkBlueInk)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
    }
}
