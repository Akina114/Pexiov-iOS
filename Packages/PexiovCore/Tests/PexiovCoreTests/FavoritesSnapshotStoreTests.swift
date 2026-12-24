import Foundation
import Testing
@testable import PexiovCore

private func sampleIllust(id: Int64, title: String = "work") -> Illust {
    Illust(
        rank: 0,
        id: id,
        title: title,
        userName: "artist",
        userId: 42,
        tags: ["tag"],
        width: 1200,
        height: 1600,
        viewCount: 10,
        thumbUrl: "https://i.pximg.net/\(id).jpg"
    )
}

private func makeStore() -> FavoritesSnapshotStore {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("favorites-store-\(UUID().uuidString)", isDirectory: true)
    return FavoritesSnapshotStore(directory: dir)
}

private func removeDirectory(of store: FavoritesSnapshotStore) {
    try? FileManager.default.removeItem(at: store.directory)
}

@Suite struct FavoritesSnapshotStoreTests {
    @Test func freshInstallStartsEmpty() {
        let store = makeStore()
        defer { removeDirectory(of: store) }

        let result = store.loadOrMigrate(
            legacyDevice: nil,
            legacyCopies: nil,
            legacyPrivateCopies: nil,
            legacyPending: nil
        )
        #expect(result.device.isEmpty)
        #expect(result.copies.isEmpty)
        #expect(result.privateCopies.isEmpty)
        #expect(result.pendingUpload == nil)
        #expect(!result.removeLegacyDeviceKey)
        #expect(!result.removeLegacyCopiesKey)
        #expect(!result.removeLegacyPrivateCopiesKey)
        #expect(!result.removeLegacyPendingKey)
        #expect(result.errors.isEmpty)
    }

    @Test func migratesLegacyUserDefaultsIntoFiles() throws {
        let store = makeStore()
        defer { removeDirectory(of: store) }

        let device = [sampleIllust(id: 101, title: "a"), sampleIllust(id: 102, title: "b")]
        let copies = [Int64(7): device]
        let privateCopies = [Int64(8): [sampleIllust(id: 201)]]
        let pending: Set<Int64> = [101, 999]

        let result = store.loadOrMigrate(
            legacyDevice: try FavoritesSnapshotStore.encodeDevice(device),
            legacyCopies: try FavoritesSnapshotStore.encodeCopies(copies),
            legacyPrivateCopies: try FavoritesSnapshotStore.encodeCopies(privateCopies),
            legacyPending: try FavoritesSnapshotStore.encodePending(pending)
        )

        #expect(result.device == device)
        #expect(result.copies == copies)
        #expect(result.privateCopies == privateCopies)
        #expect(result.pendingUpload == pending)
        #expect(result.removeLegacyDeviceKey)
        #expect(result.removeLegacyCopiesKey)
        #expect(result.removeLegacyPrivateCopiesKey)
        #expect(result.removeLegacyPendingKey)
        #expect(result.errors.isEmpty)

        for name in FavoritesSnapshotStore.FileName.allCases {
            #expect(store.fileExists(name))
        }

        // 再次加载只读新文件，不再依赖旧键。
        let reloaded = store.loadOrMigrate(
            legacyDevice: nil,
            legacyCopies: nil,
            legacyPrivateCopies: nil,
            legacyPending: nil
        )
        #expect(reloaded.device == device)
        #expect(reloaded.copies == copies)
        #expect(reloaded.privateCopies == privateCopies)
        #expect(reloaded.pendingUpload == pending)
        #expect(!reloaded.removeLegacyDeviceKey)
        #expect(!reloaded.removeLegacyPendingKey)
    }

    @Test func corruptLegacyDataIsKeptAndDoesNotCrash() {
        let store = makeStore()
        defer { removeDirectory(of: store) }

        let corrupt = Data("not json".utf8)
        let result = store.loadOrMigrate(
            legacyDevice: corrupt,
            legacyCopies: corrupt,
            legacyPrivateCopies: nil,
            legacyPending: corrupt
        )
        #expect(result.device.isEmpty)
        #expect(result.copies.isEmpty)
        #expect(result.pendingUpload == nil)
        #expect(!result.removeLegacyDeviceKey)
        #expect(!result.removeLegacyCopiesKey)
        #expect(!result.removeLegacyPendingKey)
        #expect(!store.fileExists(.device))
        #expect(result.errors.count >= 3)
    }

    @Test func corruptFileRecoversFromLegacyOnlyAfterWriteSucceeds() throws {
        let store = makeStore()
        defer { removeDirectory(of: store) }

        let legacyDevice = [sampleIllust(id: 301)]
        try store.write(Data("{broken".utf8), to: .device)

        let result = store.loadOrMigrate(
            legacyDevice: try FavoritesSnapshotStore.encodeDevice(legacyDevice),
            legacyCopies: nil,
            legacyPrivateCopies: nil,
            legacyPending: nil
        )
        #expect(result.device == legacyDevice)
        #expect(result.removeLegacyDeviceKey)
        #expect(result.errors.count == 1)

        let reloaded = store.loadOrMigrate(
            legacyDevice: nil,
            legacyCopies: nil,
            legacyPrivateCopies: nil,
            legacyPending: nil
        )
        #expect(reloaded.device == legacyDevice)
    }

    @Test func existingFilesWinOverLegacyDefaults() throws {
        let store = makeStore()
        defer { removeDirectory(of: store) }

        let newDevice = [sampleIllust(id: 401)]
        try store.write(try FavoritesSnapshotStore.encodeDevice(newDevice), to: .device)

        let result = store.loadOrMigrate(
            legacyDevice: try FavoritesSnapshotStore.encodeDevice([sampleIllust(id: 400)]),
            legacyCopies: nil,
            legacyPrivateCopies: nil,
            legacyPending: nil
        )
        #expect(result.device == newDevice)
        #expect(!result.removeLegacyDeviceKey)
    }
}
