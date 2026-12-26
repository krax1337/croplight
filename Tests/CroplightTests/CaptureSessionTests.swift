import Foundation
import Testing

@testable import Croplight

@Test func fileNameTellsWhenTheScreenshotWasTaken() throws {
    let date = Date(timeIntervalSince1970: 1_798_303_085)
    let almaty = try #require(TimeZone(secondsFromGMT: 5 * 60 * 60))
    #expect(CaptureSession.fileName(for: date, in: almaty) == "Screenshot 2026-12-26 at 21.38.05.png")
}

@Test func sharingRemovesOnlyFilesOlderThanADay() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    for (name, hoursAgo) in [("old.png", 25.0), ("recent.png", 1.0)] {
        FileManager.default.createFile(
            atPath: folder.appending(path: name).path, contents: Data(),
            attributes: [.modificationDate: Date.now.addingTimeInterval(-hoursAgo * 60 * 60)])
    }

    let file = try CaptureSession.sharedFile(named: "new.png", in: folder)

    #expect(file.lastPathComponent == "new.png")
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["recent.png"])
}
