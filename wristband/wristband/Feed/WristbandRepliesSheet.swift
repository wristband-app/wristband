//
//  WristbandRepliesSheet.swift
//  wristband
//
//  One-level replies on a feed wristband. Replies do not nest.
//

import SwiftUI

struct WristbandRepliesSheet: View {
    let wristbandID: UUID
    @Bindable var social: WristbandSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var reporting: WristbandReply?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if social.isLoadingReplies && social.replies.isEmpty {
                    SkeletonRows(count: 3, avatar: nil, label: "Loading replies")
                        .padding(.horizontal, Spacing.lg)
                } else if let error = social.replyError, social.replies.isEmpty {
                    Text(error)
                        .wbType(.body)
                        .foregroundStyle(Color.wbDanger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Spacing.lg)
                } else if social.replies.isEmpty {
                    Text("No replies yet.")
                        .wbType(.body)
                        .foregroundStyle(Color.wbSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Spacing.lg)
                } else {
                    if let error = social.replyError {
                        Text(error)
                            .wbType(.body)
                            .foregroundStyle(Color.wbDanger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Spacing.lg)
                            .padding(.top, Spacing.sm)
                    }
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(social.replies) { reply in
                                HStack(alignment: .top, spacing: Spacing.sm) {
                                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                                        Text(reply.authorName)
                                            .wbType(.headline)
                                            .foregroundStyle(Color.wbInk)
                                        Text(reply.body)
                                            .wbType(.body)
                                            .foregroundStyle(Color.wbInk)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityElement(children: .combine)
                                    replyMenu(reply)
                                }
                                .padding(.vertical, Spacing.sm)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(Color.wbHairline).frame(height: 1)
                                }
                            }
                        }
                        .padding(.horizontal, Spacing.lg)
                    }
                }

                Spacer(minLength: 0)

                HStack(alignment: .bottom, spacing: Spacing.sm) {
                    TextField("Reply", text: $social.replyDraft, axis: .vertical)
                        .wbType(.body)
                        .lineLimit(1...4)
                    Button("Send") {
                        Task { await social.sendReply(wristbandID: wristbandID) }
                    }
                    .buttonStyle(.wbFill)
                    .disabled(social.isSendingReply || social.replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(Spacing.lg)
            }
            .background(Color.wbPaper)
            .navigationTitle("Replies")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task { await social.loadReplies(wristbandID: wristbandID) }
            .sheet(item: $reporting) { reply in
                ReportSheet(target: ReportTarget(userID: reply.authorID, label: reply.authorName, replyID: reply.id)) { blocked in
                    if blocked { Task { await social.loadReplies(wristbandID: wristbandID) } }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func replyMenu(_ reply: WristbandReply) -> some View {
        Menu {
            if social.isMine(reply) {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    Task { await social.deleteReply(reply, wristbandID: wristbandID) }
                }
            } else {
                Button("Report or block", systemImage: "flag") { reporting = reply }
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(Color.wbSecondary)
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Options for \(reply.authorName)'s reply")
    }
}

#Preview("Replies") {
    WristbandRepliesSheet(wristbandID: UUID(), social: WristbandSocialStore(client: nil))
}

#Preview("Replies · AX5") {
    WristbandRepliesSheet(wristbandID: UUID(), social: WristbandSocialStore(client: nil))
        .environment(\.dynamicTypeSize, .accessibility5)
}
