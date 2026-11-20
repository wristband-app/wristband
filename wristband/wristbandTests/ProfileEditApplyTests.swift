//
//  ProfileEditApplyTests.swift
//  wristbandTests
//
//  F5-02: applying an edit from the detail screen to the Profile list.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("Profile edit apply")
struct ProfileEditApplyTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func makeModel() async -> ProfileViewModel {
        let reader = StubProfileReader()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        let model = ProfileViewModel(
            reader: reader, deleter: StubWristbandDeleter(), undoWindow: .seconds(3600), calendar: Self.utc
        )
        await model.load()
        return model
    }

    @Test("applyEdit replaces by id and updates stats and groups")
    func replaces() async {
        let model = await makeModel()
        let target = model.wristbands[0]
        model.grouping = .score
        #expect(model.groups.first?.items.contains { $0.id == target.id } == true)
        let before = model.stats

        model.applyEdit(target.edited(score: 6, note: "", visibility: .friends))

        #expect(model.wristbands[0].score == 6)
        #expect(model.stats != before)
        #expect(model.groups.first?.items.contains { $0.id == target.id } == false)
    }

    @Test("applyEdit ignores unknown ids and the wristband in its Undo window")
    func ignores() async {
        let model = await makeModel()
        let before = model.wristbands
        model.applyEdit(before[0].edited(score: 1, note: "", visibility: .friends).withID(UUID()))
        #expect(model.wristbands == before)

        let removed = before[1]
        model.remove(removed.id)
        model.applyEdit(removed.edited(score: 1, note: "", visibility: .friends))
        #expect(model.wristbands.contains { $0.id == removed.id } == false)
    }

    @Test("applyEdit keeps expanded groups open")
    func keepsExpanded() async {
        let model = await makeModel()
        guard let group = model.groups.first(where: { $0.items.count > 1 }) else {
            Issue.record("fixtures need a stack"); return
        }
        model.toggle(group.id)
        model.applyEdit(group.items[0].edited(score: group.items[0].score, note: "x", visibility: .everyone))
        #expect(model.isExpanded(group.id))
    }

    @Test("edited keeps id, serial and event, and stores a blank note as nil")
    func edited() {
        let original = ProfileFixtures.wristbands()[0]
        let edit = original.edited(score: 4, note: "  \n", visibility: .everyone)
        #expect(edit.id == original.id && edit.serial == original.serial && edit.event == original.event)
        #expect(edit.score == 4 && edit.note == nil && edit.visibility == .everyone)
        #expect(original.edited(score: 4, note: "Great", visibility: .friends).note == "Great")
    }

    @Test("defaults for the old initialiser")
    func defaults() {
        let event = ProfileFixtures.wristbands()[1].event
        let plain = ProfileWristband(id: UUID(), score: 5, serial: 1, event: event)
        #expect(plain.note == nil && plain.visibility == .friends)
    }
}

private extension ProfileWristband {
    func withID(_ newID: UUID) -> ProfileWristband {
        ProfileWristband(id: newID, score: score, serial: serial, event: event, note: note, visibility: visibility)
    }
}
