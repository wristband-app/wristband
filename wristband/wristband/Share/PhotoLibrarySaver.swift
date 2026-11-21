//
//  PhotoLibrarySaver.swift
//  wristband
//
//  Add-only Photos access (NSPhotoLibraryAddUsageDescription). Saves the PNG as-is so alpha is kept.
//

import Photos

nonisolated protocol PhotoSaving {
    func savePNG(_ data: Data) async throws
}

nonisolated struct PhotoLibrarySaver: PhotoSaving {
    func savePNG(_ data: Data) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw PhotoSaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }
}
