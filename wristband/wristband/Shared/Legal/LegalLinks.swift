//
//  LegalLinks.swift
//  wristband
//
//  Where the Terms, Privacy Policy and support live (the wristband-app/wristband-web site on
//  GitHub Pages). The same URLs go in App Store Connect. If the site moves to a custom domain,
//  change `site` only.
//

import Foundation
import SwiftUI

nonisolated enum LegalLinks {
    static let site = URL(string: "https://wristband-app.github.io/wristband-web/")!
    static let terms = site.appendingPathComponent("terms.html")
    static let privacy = site.appendingPathComponent("privacy.html")
    /// Opens the site's Contact form (it reads the #contact hash).
    static let support = URL(string: "https://wristband-app.github.io/wristband-web/#contact")!

    /// Artist photos come from Wikimedia Commons; each photo's own credit links to its file page.
    static let photoCredits = URL(string: "https://commons.wikimedia.org/")!

    /// Minimum age in the Terms; the Welcome age check uses the same number.
    static let minimumAge = 13

    /// Welcome fine print with tappable Terms and Privacy Policy links.
    static var agreementLine: AttributedString {
        var line = AttributedString("By continuing you agree to the ")
        var terms = AttributedString("Terms")
        terms.link = Self.terms
        terms.underlineStyle = .single
        var privacy = AttributedString("Privacy Policy")
        privacy.link = Self.privacy
        privacy.underlineStyle = .single
        line += terms
        line += AttributedString(" and ")
        line += privacy
        line += AttributedString(".")
        return line
    }
}
