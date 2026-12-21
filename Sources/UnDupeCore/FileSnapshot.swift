import Foundation

/// Mutation checks use filesystem identity, never just a matching filename.
struct FileSnapshot: Hashable, Sendable {
    let device: UInt64
    let inode: UInt64
    let directory: Bool
    let size: Int64
    let changeSeconds: Int
    let changeNanos: Int

    init?(_ path: String) {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_flags & 0x4000_0000 == 0 else { return nil }
        let type = info.st_mode & S_IFMT
        guard type == S_IFREG || type == S_IFDIR else { return nil }
        device = UInt64(bitPattern: Int64(info.st_dev))
        inode = info.st_ino
        directory = type == S_IFDIR
        size = info.st_size
        changeSeconds = info.st_ctimespec.tv_sec
        changeNanos = info.st_ctimespec.tv_nsec
    }

    func matches(_ file: FileNode) -> Bool {
        directory == file.isDirectory && (file.inode == 0 ||
            (inode == file.inode && (file.deviceID == 0 || device == file.deviceID)))
    }

    /// Refuse redirected cleanup roots as well as symlinks at the leaf.
    static func underHome(_ path: String, home: String) -> FileSnapshot? {
        guard path.hasPrefix(home + "/") else { return nil }
        var current = home
        let parts = path.dropFirst(home.count + 1).split(separator: "/")
        guard let leaf = parts.last, !parts.contains(".."), !parts.contains(".") else { return nil }
        for part in parts.dropLast() {
            current += "/" + part
            guard FileSnapshot(current)?.directory == true else { return nil }
        }
        return FileSnapshot(current + "/" + leaf)
    }
}
