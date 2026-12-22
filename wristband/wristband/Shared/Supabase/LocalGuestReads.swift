//
//  LocalGuestReads.swift
//  wristband
//
//  Temporary Debug guest walkthrough: a local guest has no Supabase session
//  because hosted Anonymous sign-ins are off. Public event reads still work
//  with the publishable key; personal tables stay empty instead of failing.
//

import Foundation
import Supabase

enum LocalGuestReads {
    /// True when the client is configured and there is no signed-in user.
    /// The shell only reaches these readers while `AuthStore.isSignedIn`, so
    /// this is the local guest path (or a session that already ended).
    static func isActive(_ client: SupabaseClient?) -> Bool {
        client != nil && client?.auth.currentUser == nil
    }
}
