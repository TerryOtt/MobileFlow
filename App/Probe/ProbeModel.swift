import Foundation
import Observation
import UIKit

/// The probe's screen state. Folder access and file work happen off the main
/// actor; this class only starts them and shows their results.
@MainActor
@Observable
final class ProbeModel {
    struct Folder: Equatable {
        var url: URL
        var identity: VolumeIdentity
    }

    var source: Folder?
    var destination: Folder?
    var folderNotes: [FolderRole: String] = [:]

    var sourceFiles: [SourceFile] = []
    var listingErrors: [String] = []
    var listingTruncated = false
    var isListing = false
    var selected: Set<String> = []

    var bufferBytes = ProbePlan.defaultBuffer
    var readCache: RunRecord.ReadCache = .default

    var isRunning = false
    var progress: ProbeProgress?
    var lastRun: RunRecord?
    var savedRuns: [RunRecord] = []
    var unreadableRuns = 0
    var message: String?

    let store: RunStore
    let build = BuildInfo(bundle: .main)
    @ObservationIgnored private var runTask: Task<RunRecord, Never>?

    init(store: RunStore = RunStore()) {
        self.store = store
        for role in FolderRole.allCases {
            switch FolderBookmarks.restore(role: role) {
            case .none:
                break
            case .folder(let url):
                setFolder(url, role: role)
            case .failed(let why):
                folderNotes[role] = "The saved folder could not be reopened (\(why)). Choose it again."
            }
        }
        reloadRuns()
    }

    // MARK: Folders

    func pick(_ url: URL, role: FolderRole) {
        do {
            try url.withSecurityScope { try FolderBookmarks.save(url, role: role) }
            folderNotes[role] = nil
        } catch {
            folderNotes[role] = "The folder was opened, but iPadOS refused a bookmark, so a relaunch will ask for it again (\(error.localizedDescription))."
        }
        setFolder(url, role: role)
    }

    private func setFolder(_ url: URL, role: FolderRole) {
        let identity = url.withSecurityScope { VolumeIdentity.read(folder: url) }
        let folder = Folder(url: url, identity: identity)
        switch role {
        case .source:
            source = folder
            listSourceFiles()
        case .destination:
            destination = folder
        }
    }

    func refreshIdentities() {
        if let s = source {
            source?.identity = s.url.withSecurityScope { VolumeIdentity.read(folder: s.url) }
        }
        if let d = destination {
            destination?.identity = d.url.withSecurityScope { VolumeIdentity.read(folder: d.url) }
        }
    }

    func listSourceFiles() {
        guard let url = source?.url else { return }
        isListing = true
        sourceFiles = []
        selected = []
        listingErrors = []
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                url.withSecurityScope { SourceListing.list(folder: url) }
            }.value
            guard self.source?.url == url else { return }
            self.sourceFiles = result.files
            self.listingErrors = result.errors
            self.listingTruncated = result.truncated
            self.isListing = false
        }
    }

    // MARK: Plan

    var selectedFiles: [SourceFile] {
        sourceFiles.filter { selected.contains($0.id) }
    }

    func plan(runID: String) -> ProbePlan? {
        guard let source, let destination else { return nil }
        return ProbePlan(
            runID: runID,
            sourceFolder: source.url,
            destinationFolder: destination.url,
            files: selectedFiles,
            bufferBytes: bufferBytes,
            readCache: readCache
        )
    }

    /// Why the Copy button is off, in the order a person fixes them.
    var problems: [String] {
        guard let source else { return ["Choose a source folder."] }
        guard let destination else { return ["Choose a destination folder."] }
        guard let plan = self.plan(runID: "00000000T000000Z-0000") else { return [] }
        return ProbePreflight.problems(plan: plan, source: source.identity, destination: destination.identity)
    }

    // MARK: Run

    func start() {
        guard !isRunning else { return }
        refreshIdentities()
        guard let source, let destination else { return }
        let started = Date()
        let runID = ProbePaths.makeRunID(date: started, random: UInt16.random(in: 0...UInt16.max))
        guard let plan = self.plan(runID: runID) else { return }
        let refusals = ProbePreflight.problems(plan: plan, source: source.identity, destination: destination.identity)
        guard refusals.isEmpty else {
            message = refusals.joined(separator: " ")
            return
        }

        let device = UIDevice.current
        let record = RunRecord(
            runID: runID,
            startedAt: started,
            finishedAt: nil,
            outcome: .running,
            device: .init(model: RunRecord.DeviceInfo.hardwareModel(), systemName: device.systemName, systemVersion: device.systemVersion),
            app: .init(version: build.version, build: build.build),
            settings: .init(bufferBytes: plan.bufferBytes, readCache: plan.readCache),
            source: .init(identity: source.identity),
            destination: .init(identity: destination.identity),
            runFolder: "\(ProbePaths.probeFolderName)/\(runID)",
            files: [],
            note: nil
        )

        isRunning = true
        message = nil
        progress = nil
        // Keep the screen on: a lock suspends the app, and lifecycle is a
        // later card's question, not this probe's.
        UIApplication.shared.isIdleTimerDisabled = true

        // Both scopes are held from here until the run returns, and no
        // longer.
        let sourceScoped = plan.sourceFolder.startAccessingSecurityScopedResource()
        let destinationScoped = plan.destinationFolder.startAccessingSecurityScopedResource()

        let copier = ProbeCopier(plan: plan)
        let task = Task.detached(priority: .userInitiated) { [self] in
            copier.run(
                into: record,
                progress: { update in
                    Task { @MainActor in self.progress = update }
                },
                isCancelled: { Task.isCancelled }
            )
        }
        runTask = task

        Task {
            let result = await task.value
            if sourceScoped { plan.sourceFolder.stopAccessingSecurityScopedResource() }
            if destinationScoped { plan.destinationFolder.stopAccessingSecurityScopedResource() }
            self.finish(result)
        }
    }

    func cancel() {
        runTask?.cancel()
    }

    private func finish(_ result: RunRecord) {
        UIApplication.shared.isIdleTimerDisabled = false
        runTask = nil
        isRunning = false
        lastRun = result
        do {
            try store.save(result)
        } catch {
            message = "The run finished, but its record could not be saved on the iPad: \(error.localizedDescription)"
        }
        reloadRuns()
        refreshIdentities()
    }

    func reloadRuns() {
        let loaded = store.load()
        savedRuns = loaded.runs
        unreadableRuns = loaded.unreadable
    }
}
