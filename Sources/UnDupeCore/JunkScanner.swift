import Foundation

/// One removable junk item (a cache folder, a log, a derived-data tree…).
public struct JunkItem: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let sizeBytes: Int64
    let snapshot: FileSnapshot
}

/// A named group of junk items with a one-line explanation of why it's safe.
public struct JunkCategory: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let explanation: String
    public let items: [JunkItem]
    /// Whether the one-click Automatic Cleanup may include this category.
    /// False for anything that can't simply be rebuilt on demand: it is still
    /// listed for review, but never pre-selected and never deleted permanently.
    public let isAutoCleanable: Bool
    public var totalBytes: Int64 { items.reduce(0) { $0 + $1.sizeBytes } }
}

/// Scans specific cleanup locations. Personal downloads are an explicit, separate review.
public enum JunkScanner {

    /// A candidate path with a display name, before sizing.
    private struct Candidate { let name: String; let path: String }

    private struct Group {
        let name: String
        let explanation: String
        let candidates: [Candidate]
        var isAutoCleanable = true
    }

    // MARK: - Scan

    /// - Parameter home: the home directory to look under. A parameter so the
    ///   allowlist can be tested against a scratch directory.
    public static func scan(home: String = NSHomeDirectory(), includeDownloads: Bool = false) -> [JunkCategory] {
        func entries(_ relative: String) -> [Candidate] {
            let dir = home + "/" + relative
            guard FileSnapshot.underHome(dir, home: home)?.directory == true else { return [] }
            return children(of: dir)
        }

        let downloads = includeDownloads ? entries("Downloads").filter { item in
            guard let file = FileSnapshot(item.path), !file.directory else { return false }
            let ext = (item.name as NSString).pathExtension.lowercased()
            guard !["download", "part", "crdownload", "icloud"].contains(ext) else { return false }
            return ["dmg", "pkg", "iso", "zip", "xip", "7z", "rar", "gz", "tar"].contains(ext)
                || file.size >= 100_000_000
        } : []

        let archives = entries("Library/Developer/Xcode/Archives").flatMap { date in
            guard FileSnapshot.underHome(date.path, home: home)?.directory == true else { return [Candidate]() }
            return children(of: date.path).filter { $0.name.hasSuffix(".xcarchive") }
                .map { Candidate(name: date.name + " · " + $0.name, path: $0.path) }
        }

        let groups: [Group] = [
            Group(
                name: "Downloads",
                explanation: "Installers, archives and files of 100 MB or more. Check each file in Finder first. It may be your only copy.",
                candidates: downloads,
                isAutoCleanable: false
            ),
            Group(
                name: "Xcode Archives",
                explanation: "These builds and debug symbols may be needed to ship or read crash reports. Keep any you still need.",
                candidates: archives,
                isAutoCleanable: false
            ),
            Group(
                name: "User Caches",
                explanation: "Apps may need to rebuild caches or download offline content again.",
                candidates: entries("Library/Caches")
            ),
            Group(
                name: "Logs",
                explanation: "Keep logs you may need for troubleshooting.",
                candidates: entries("Library/Logs")
            ),
            Group(
                name: "Xcode & Developer",
                explanation: "Derived data and device support — large and regenerable.",
                candidates: [
                    Candidate(name: "Derived Data", path: "\(home)/Library/Developer/Xcode/DerivedData"),
                    Candidate(name: "iOS DeviceSupport", path: "\(home)/Library/Developer/Xcode/iOS DeviceSupport"),
                    Candidate(name: "Simulator Caches", path: "\(home)/Library/Developer/CoreSimulator/Caches"),
                ]
            ),
        ]

        // Size every candidate in parallel (cache trees can be large).
        var snapshots: [String: FileSnapshot] = [:]
        for group in groups {
            for item in group.candidates {
                snapshots[item.path] = FileSnapshot.underHome(item.path, home: home)
            }
        }
        let sizes = FileSizing.parallelSizes(Array(snapshots.keys))

        return groups.compactMap { group in
            let items = group.candidates
                .compactMap { candidate -> JunkItem? in
                    let size = sizes[candidate.path] ?? 0
                    guard let snapshot = snapshots[candidate.path], size > 0, ProtectedPaths.isDeletable(candidate.path) else { return nil }
                    return JunkItem(name: candidate.name, path: candidate.path, sizeBytes: size, snapshot: snapshot)
                }
                .sorted { $0.sizeBytes > $1.sizeBytes }
            guard !items.isEmpty else { return nil }
            return JunkCategory(
                name: group.name,
                explanation: group.explanation,
                items: items,
                isAutoCleanable: group.isAutoCleanable
            )
        }
    }

    // MARK: - Remove

    public static func remove(_ items: [JunkItem]) -> [TrashResult] {
        remove(items, home: NSHomeDirectory())
    }

    static func remove(_ items: [JunkItem], home: String) -> [TrashResult] {
        items.map { item in
            guard FileSnapshot.underHome(item.path, home: home) == item.snapshot else {
                return TrashResult(path: item.path, success: false, reclaimedBytes: 0,
                                   error: "Item changed since scanning. Review it again.")
            }
            return SafeDelete.moveToTrash([SafeDelete.TrashTarget(path: item.path, size: item.sizeBytes)])[0]
        }
    }

    // MARK: - Candidate building

    private static func children(of dir: String) -> [Candidate] {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        return entries
            .filter { !$0.hasPrefix(".") }
            .map { Candidate(name: $0, path: "\(dir)/\($0)") }
    }
}
