//
//  AppleReauthorizer.swift
//  wristband
//
//  F10-05b: thin AuthenticationServices glue. Shows the Apple ID sheet with no scopes and
//  returns the fresh authorization code plus the Apple user id. Checked on device only.
//

import AuthenticationServices
import UIKit

enum AppleReauthorizerError: Error {
    case missingAuthorizationCode
}

@MainActor
final class AppleReauthorizer: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {

    private var controller: ASAuthorizationController?
    private var continuation: CheckedContinuation<AppleReauthorization, Error>?

    func reauthorize() async throws -> AppleReauthorization {
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller // the controller holds its delegate weakly
            controller.performRequests()
        }
    }

    private func finish(_ result: Result<AppleReauthorization, Error>) {
        let pending = continuation
        continuation = nil
        controller = nil
        pending?.resume(with: result)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let codeData = credential.authorizationCode,
              let code = String(data: codeData, encoding: .utf8)
        else {
            finish(.failure(AppleReauthorizerError.missingAuthorizationCode))
            return
        }
        finish(.success(AppleReauthorization(authorizationCode: code, user: credential.user)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        finish(.failure(AppleSignInSupport.mapError(error)))
    }

    /// The bare-window fallback is only reached with no window scene, which a foreground app never has.
    @available(iOS, deprecated: 26.0)
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene.map { $0.keyWindow ?? UIWindow(windowScene: $0) } ?? ASPresentationAnchor()
    }
}
