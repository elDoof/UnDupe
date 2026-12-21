import SwiftUI
import UnDupeCore

/// One-click "Automatic Cleanup" modal. Presented over the cleanup dashboard.
///
/// Deliberately scoped to **System Junk** only — caches, logs, and developer
/// leftovers. That's the one category safe to clear without per-file judgment:
/// it's strictly allowlisted to `~/Library`, passes `ProtectedPaths.isDeletable`,
/// and goes to the Trash (recoverable). App leftovers, extensions, and startup
/// items are intentionally excluded — those need deliberate per-item review.
///
/// The user picks which categories to clear; each shows a live size preview.
struct AutoCleanupSheet: View {
    @EnvironmentObject var cleanup: CleanupModel
    @Environment(\.dismiss) private var dismiss

    /// Where the modal is in its flow.
    private enum Phase: Equatable {
        case selecting
        case cleaning
        case done(reclaimed: Int64, failed: Int)
    }

    /// Category names selected for cleaning. Defaults to all once a scan lands.
    @State private var selected: Set<String> = []
    @State private var phase: Phase = .selecting
    /// Tracks whether we've seeded the default selection yet for this presentation.
    @State private var didSeedSelection = false
    @State private var confirmingTrash = false
    var body: some View {
        ZStack {
            Theme.windowBackground.ignoresSafeArea()
            content
                .frame(width: 480)
                .frame(minHeight: 360)
        }
        .interactiveDismissDisabled(phase == .cleaning)
        .onAppear {
            if cleanup.autoCleanableJunkCategories.isEmpty { cleanup.loadJunk() }
            seedSelectionIfNeeded()
        }
        .onChange(of: cleanup.autoCleanableJunkCategories) { _ in seedSelectionIfNeeded() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .selecting: selecting
        case .cleaning:  cleaning
        case .done(let reclaimed, let failed):
            doneView(reclaimed: reclaimed, failed: failed)
        }
    }

    // MARK: - Selecting

    private var selecting: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if cleanup.isScanningJunk && cleanup.autoCleanableJunkCategories.isEmpty {
                CleanupLoadingState(label: "Finding safe-to-clear files…")
                    .frame(maxHeight: .infinity)
            } else if cleanup.autoCleanableJunkCategories.isEmpty {
                CleanupEmptyState(
                    icon: "sparkles",
                    title: "Nothing to clean",
                    message: "No removable caches or logs were found."
                )
                .frame(maxHeight: .infinity)
            } else {
                categoryList
                footer
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "wand.and.sparkles")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Automatic Cleanup")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                    Text("Review selected categories before moving files to the Trash.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
            }

            CleanupInfoNote {
                Text("Quit active apps and finish builds first. Clearing caches can require downloads, and old diagnostic logs may be useful. Empty the Trash only after checking the results.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(20)
    }

    private var categoryList: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(cleanup.autoCleanableJunkCategories) { category in
                    categoryRow(category)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private func categoryRow(_ category: JunkCategory) -> some View {
        let isOn = selected.contains(category.id)
        return Button {
            toggle(category)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isOn ? Theme.accent : Theme.tertiaryText)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(category.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.primaryText)
                        Text(ByteFormat.string(category.totalBytes))
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.accent)
                    }
                    Text(category.explanation)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                    Text(CountFormat.string(category.items.count, "item"))
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(cornerRadius: 12)
            .hoverHighlight(cornerRadius: 12)
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Selected size")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                    Text(ByteFormat.string(selectedBytes))
                        .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.primaryText)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.25), value: selectedBytes)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)

                Button {
                    confirmingTrash = true
                } label: {
                    Label("Move \(ByteFormat.string(selectedBytes)) to Trash", systemImage: "trash")
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.danger)
                .disabled(selectedItems.isEmpty || cleanup.isScanningJunk)
            }
        }
        .padding(20)
        .background(Theme.windowBackground)
        .overlay(Divider().overlay(Theme.hairline), alignment: .top)
        .confirmationDialog("Move selected categories to Trash?", isPresented: $confirmingTrash, titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) { performClean() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(CountFormat.string(selectedItems.count, "item")) (\(ByteFormat.string(selectedBytes))) can be restored until you empty the Trash.")
        }
    }

    // MARK: - Cleaning

    private var cleaning: some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.3).tint(Theme.accent)
            Text("Moving files to the Trash…")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Done

    private func doneView(reclaimed: Int64, failed: Int) -> some View {
        VStack(spacing: 16) {
            Image(systemName: failed == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(failed == 0 ? Theme.success : Theme.danger)
            Text("Moved to Trash · \(ByteFormat.string(reclaimed))")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
            Text(Self.doneMessage(failed: failed))
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    static func doneMessage(failed: Int) -> String {
        let outcome = "Review files in the Trash before emptying it to free space."
        guard failed > 0 else { return outcome }
        return "\(CountFormat.string(failed, "item")) couldn't be removed and \(failed == 1 ? "was" : "were") left in place. \(outcome)"
    }

    // MARK: - Derived

    private var selectedItems: [JunkItem] {
        cleanup.autoCleanableJunkCategories
            .filter { selected.contains($0.id) }
            .flatMap { $0.items }
    }

    private var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    // MARK: - Logic

    private func toggle(_ category: JunkCategory) {
        if selected.contains(category.id) { selected.remove(category.id) }
        else { selected.insert(category.id) }
    }

    /// Selects every category by default the first time a non-empty scan arrives.
    private func seedSelectionIfNeeded() {
        guard !cleanup.autoCleanableJunkCategories.isEmpty else { return }
        guard !didSeedSelection else { return }
        selected = Set(cleanup.autoCleanableJunkCategories.map(\.id))
        didSeedSelection = true
    }

    private func performClean() {
        let items = selectedItems
        guard !items.isEmpty else { return }
        phase = .cleaning
        cleanup.autoCleanJunk(items) { reclaimed, failed in
            phase = .done(reclaimed: reclaimed, failed: failed)
        }
    }
}
