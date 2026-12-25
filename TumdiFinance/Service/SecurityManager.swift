import Foundation
import LocalAuthentication
import Combine

@MainActor
final class SecurityManager: ObservableObject {
    @Published var isUnlocked: Bool = true
    @Published var authErrorMessage: String?

    func lockIfEnabled(faceIDEnabled: Bool) {
        if faceIDEnabled {
            isUnlocked = false
        }
    }

    func authenticateWithBiometrics() async {
        let context = LAContext()
        var error: NSError?
        let reason = "Unlock MoneyPsychology to view your financial data."

        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            do {
                let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
                if success {
                    isUnlocked = true
                    authErrorMessage = nil
                }
            } catch {
                authErrorMessage = error.localizedDescription
            }
        } else {
            // Device has no passcode/biometrics configured
            isUnlocked = true
        }
    }
}
