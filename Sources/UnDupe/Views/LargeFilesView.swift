import SwiftUI
import UnDupeCore

/// Uses the same focused folder, confirmation and undo as the disk map.
struct LargeFilesView: View {
    @EnvironmentObject private var model: AppModel
    let folder: FileNode
    let onTrash: (FileNode) -> Void
    @State private var query = ""
    @State private var files: [FileNode] = []

    var body: some View {
        let matches = query.isEmpty ? files : files.filter { $0.path.localizedCaseInsensitiveContains(query) }
        VStack(spacing: 0) {
            HStack {
                Text("\(CountFormat.string(matches.count, "file")) · 100 MB or more on disk")
                    .font(.headline)
                Spacer()
                TextField("Filter by name or path", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 250)
            }
            .padding()
            Divider()
            if matches.isEmpty {
                Text(query.isEmpty ? "No large files in this folder." : "No matching paths.")
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(matches) { file in
                            row(file)
                            Divider()
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
        .onAppear { files = folder.largeFiles() }
        .onChange(of: folder.id) { _ in files = folder.largeFiles() }
        .onChange(of: model.trashedNodeIDs) { _ in files = folder.largeFiles() }
    }

    private func row(_ file: FileNode) -> some View {
        let blocked = ProtectedPaths.refusalReason(file.path)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(file.name).font(.body.weight(.medium))
                Text(file.path).font(.caption).foregroundStyle(Theme.secondaryText)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .help(file.path)
            Spacer()
            Text(ByteFormat.string(file.size)).monospacedDigit()
            Button { FileActions.quickLook(file.path) } label: {
                Label("Quick Look", systemImage: "eye")
            }
            RevealButton(path: file.path)
            Button(role: .destructive) { onTrash(file) } label: {
                Label("Move to Trash", systemImage: blocked == nil ? "trash" : "lock")
            }
            .disabled(blocked != nil)
            .help(blocked ?? "Move to Trash")
        }
        .labelStyle(.iconOnly)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .contextMenu {
            FileContextMenu(path: file.path, name: file.name, sizeBytes: file.size, isDirectory: false,
                            onReveal: { FileActions.reveal(file.path) }, onTrash: { onTrash(file) })
        }
    }
}
