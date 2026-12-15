import LocalAuthentication

/// Asks for Touch ID, or the Mac's password where Touch ID isn't set up.
enum Biometrics {
    static func confirm(_ reason: String) async -> Bool {
        let context = LAContext()
        var problem: NSError?
        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &problem)
            ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication
        return (try? await context.evaluatePolicy(policy, localizedReason: reason)) ?? false
    }
}
