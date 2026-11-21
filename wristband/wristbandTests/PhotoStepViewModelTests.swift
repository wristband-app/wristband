//
//  PhotoStepViewModelTests.swift
//  wristbandTests
//
//  F9-02b: save behaviour with fake storage and profile writer.
//

import Testing
import Foundation
import UIKit
@testable import wristband

private actor FakeBackend: AvatarStoring, ProfileWriting {
    struct Update: Equatable { let displayName: String?; let avatarPath: String? }
    private(set) var uploads = 0
    private(set) var updates: [Update] = []
    private(set) var removals: [String?] = []
    var failUpload = false
    var failUpdate = false

    func setFailures(upload: Bool = false, update: Bool = false) { failUpload = upload; failUpdate = update }

    func upload(_ jpeg: Data, for userID: UUID) async throws -> String {
        uploads += 1
        if failUpload { throw AccountDeleterError.notConfigured }
        return "\(userID.uuidString.lowercased())/\(uploads).jpg"
    }
    func removeAll(for userID: UUID, keeping: String?) async throws { removals.append(keeping) }
    func update(userID: UUID, displayName: String?, avatarPath: String?) async throws {
        if failUpdate { throw AccountDeleterError.notConfigured }
        updates.append(Update(displayName: displayName, avatarPath: avatarPath))
    }
}

@MainActor
@Suite("PhotoStepViewModel")
struct PhotoStepViewModelTests {

    private let userID = UUID()

    private func makeViewModel(_ backend: FakeBackend, userID: UUID? = nil) -> PhotoStepViewModel {
        PhotoStepViewModel(avatars: backend, profiles: backend, userID: userID ?? self.userID, processor: { $0 })
    }

    private var pngData: Data { PreviewImage.sample.pngData()! }

    @Test("nothing entered advances with no calls")
    func nothing() async {
        let backend = FakeBackend()
        #expect(await makeViewModel(backend).save())
        #expect(await backend.uploads == 0)
        #expect(await backend.updates.isEmpty)
    }

    @Test("name only writes the trimmed display name")
    func nameOnly() async {
        let backend = FakeBackend()
        let viewModel = makeViewModel(backend)
        viewModel.name = "  Jordan \n"
        #expect(await viewModel.save())
        #expect(await backend.updates == [.init(displayName: "Jordan", avatarPath: nil)])
        #expect(await backend.uploads == 0)
    }

    @Test("whitespace-only name writes nothing")
    func whitespaceName() async {
        let backend = FakeBackend()
        let viewModel = makeViewModel(backend)
        viewModel.name = "   "
        #expect(await viewModel.save())
        #expect(await backend.updates.isEmpty)
    }

    @Test("photo uploads, updates with the path, then removes the others")
    func photo() async {
        let backend = FakeBackend()
        let viewModel = makeViewModel(backend)
        await viewModel.usePhoto(data: pngData)
        #expect(viewModel.hasPhoto)
        #expect(await viewModel.save())
        let path = "\(userID.uuidString.lowercased())/1.jpg"
        #expect(await backend.updates == [.init(displayName: nil, avatarPath: path)])
        for _ in 0..<50 where await backend.removals.isEmpty { await Task.yield() }
        #expect(await backend.removals == [path])
    }

    @Test("upload failure shows the error and skips the update")
    func uploadFails() async {
        let backend = FakeBackend()
        await backend.setFailures(upload: true)
        let viewModel = makeViewModel(backend)
        await viewModel.usePhoto(data: pngData)
        #expect(await viewModel.save() == false)
        #expect(viewModel.saveError == PhotoStepViewModel.saveErrorMessage)
        #expect(viewModel.canContinue)
        #expect(await backend.updates.isEmpty)
    }

    @Test("retry after an update failure does not upload again")
    func retryKeepsUpload() async {
        let backend = FakeBackend()
        await backend.setFailures(update: true)
        let viewModel = makeViewModel(backend)
        await viewModel.usePhoto(data: pngData)
        #expect(await viewModel.save() == false)
        await backend.setFailures()
        #expect(await viewModel.save())
        #expect(await backend.uploads == 1)
    }

    @Test("a new pick resets the uploaded path")
    func newPickReuploads() async {
        let backend = FakeBackend()
        await backend.setFailures(update: true)
        let viewModel = makeViewModel(backend)
        await viewModel.usePhoto(data: pngData)
        _ = await viewModel.save()
        await backend.setFailures()
        await viewModel.usePhoto(data: pngData)
        #expect(await viewModel.save())
        #expect(await backend.uploads == 2)
    }

    @Test("a processing failure sets the photo error and keeps no photo")
    func processingFails() async {
        let viewModel = PhotoStepViewModel(avatars: FakeBackend(), profiles: FakeBackend(), userID: userID,
                                           processor: { _ in throw AvatarImage.Failure.unreadable })
        await viewModel.usePhoto(data: Data([1]))
        #expect(viewModel.photoError == PhotoStepViewModel.photoErrorMessage)
        #expect(!viewModel.hasPhoto)
        #expect(viewModel.canContinue)
    }

    @Test("name clamps to 40 Unicode scalars, dropping whole graphemes")
    func clamp() {
        let viewModel = makeViewModel(FakeBackend())
        viewModel.name = String(repeating: "a", count: 39) + "👨‍👩‍👧"
        #expect(viewModel.name == String(repeating: "a", count: 39))
        viewModel.name = String(repeating: "b", count: 60)
        #expect(viewModel.name.unicodeScalars.count == 40)
    }

    @Test("no user advances with no calls")
    func noUser() async {
        let backend = FakeBackend()
        let viewModel = PhotoStepViewModel(avatars: backend, profiles: backend, userID: nil, processor: { $0 })
        viewModel.name = "Jordan"
        #expect(await viewModel.save())
        #expect(await backend.updates.isEmpty)
    }

    @Test("control characters are stripped without breaking emoji sequences")
    func controlCharacters() {
        let viewModel = makeViewModel(FakeBackend())
        viewModel.name = "Jo\tdan"
        #expect(viewModel.name == "Jodan")
        viewModel.name = "A\u{2028}B 👨‍👩‍👧"
        #expect(viewModel.name == "AB 👨‍👩‍👧")
    }

    @Test("usePhoto while saving is ignored and Continue stays disabled")
    func ignoredWhileSaving() async {
        let backend = StallingBackend()
        let viewModel = PhotoStepViewModel(avatars: backend, profiles: backend, userID: userID, processor: { $0 })
        await viewModel.usePhoto(data: pngData)
        let saving = Task { await viewModel.save() }
        for _ in 0..<100 where viewModel.phase != .saving { await Task.yield() }
        #expect(viewModel.phase == .saving)
        await viewModel.usePhoto(data: pngData)
        #expect(viewModel.phase == .saving)
        #expect(!viewModel.canContinue)
        saving.cancel()
    }
}

private struct StallingBackend: AvatarStoring, ProfileWriting {
    func upload(_ jpeg: Data, for userID: UUID) async throws -> String {
        try await Task.sleep(for: .seconds(60))
        return "x"
    }
    func removeAll(for userID: UUID, keeping: String?) async throws {}
    func update(userID: UUID, displayName: String?, avatarPath: String?) async throws {}
}
