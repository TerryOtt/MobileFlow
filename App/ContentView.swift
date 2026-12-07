import SwiftUI
import UniformTypeIdentifiers

/// The storage probe for card #0005: one source folder, one destination
/// folder, a few fixture files, and the timings of copying them.
struct ContentView: View {
    @State private var model = ProbeModel()
    @State private var pickingRole: FolderRole?
    @State private var pickerShown = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(model.build.summary).monospacedDigit()
                    Text("Storage probe (card #0005). Use fixture data only. The probe reads the source and never writes to it, writes only into a new MobileFlow-probe folder on the destination, and deletes nothing.")
                        .foregroundStyle(.secondary)
                }

                FolderSection(role: .source, folder: model.source, note: model.folderNotes[.source], disabled: model.isRunning) {
                    pickingRole = .source
                    pickerShown = true
                }
                FolderSection(role: .destination, folder: model.destination, note: model.folderNotes[.destination], disabled: model.isRunning) {
                    pickingRole = .destination
                    pickerShown = true
                }

                SettingsSection(model: model)
                SourceFilesSection(model: model)
                RunControlSection(model: model)

                if let run = model.lastRun {
                    RunDetailSection(title: "Last run", run: run, store: model.store)
                }
                SavedRunsSection(model: model)
            }
            .navigationTitle("MobileFlow probe")
            .fileImporter(isPresented: $pickerShown, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                guard let role = pickingRole else { return }
                switch result {
                case .success(let urls):
                    if let url = urls.first { model.pick(url, role: role) }
                case .failure(let error):
                    model.folderNotes[role] = "The folder picker failed: \(error.localizedDescription)"
                }
            }
        }
    }
}

struct FolderSection: View {
    let role: FolderRole
    let folder: ProbeModel.Folder?
    let note: String?
    let disabled: Bool
    let choose: () -> Void

    private var buttonTitle: String {
        folder == nil ? "Choose \(role.title.lowercased())…" : "Choose another folder…"
    }

    var body: some View {
        Section {
            Button(buttonTitle, action: choose)
                .disabled(disabled)
            if let note {
                Label(note, systemImage: "exclamationmark.triangle")
            }
            if let folder {
                IdentityRows(identity: folder.identity)
            }
        } header: {
            Text(role == .source ? "Source folder (read-only)" : "Destination folder")
        } footer: {
            Text("As iPadOS reports it. None of these values proves which physical device this is (card #0010).")
        }
    }
}

struct IdentityRows: View {
    let identity: VolumeIdentity

    var body: some View {
        Row("Folder", identity.folderName)
        Row("Path", identity.folderPath)
        Row("Volume name", identity.volumeName)
        Row("Volume UUID", identity.volumeUUID)
        Row("Volume identifier", identity.volumeIdentifier)
        Row("Format", identity.formatDescription)
        Row("Type (URL values)", identity.typeName)
        Row("Type (statfs)", identity.fileSystemType)
        Row("Capacity", identity.totalCapacity.map { Format.bytes($0) })
        Row("Free", identity.availableCapacity.map { Format.bytes($0) })
        Row("Free for important use", identity.availableCapacityForImportantUsage.map { Format.bytes($0) })
        Row("Mounted on", identity.mountedOn)
        Row("Mounted from", identity.mountedFrom)
        Row("File-system ID", identity.fileSystemID)
        Row("Block size", identity.blockSize.map { "\($0) bytes" })
        Row("Removable, ejectable, internal", [identity.isRemovable, identity.isEjectable, identity.isInternal].map(yesNo).joined(separator: ", "))
        Row("Read-only", yesNo(identity.isReadOnly))
        ForEach(identity.readErrors, id: \.self) { error in
            Label(error, systemImage: "exclamationmark.triangle")
        }
    }

    private func yesNo(_ value: Bool?) -> String {
        switch value {
        case .some(true): "Yes"
        case .some(false): "No"
        case .none: "Not reported"
        }
    }
}

struct Row: View {
    let label: String
    let value: String?

    init(_ label: String, _ value: String?) {
        self.label = label
        self.value = value
    }

    var body: some View {
        LabeledContent(label) {
            Text(value ?? "Not reported")
                .textSelection(.enabled)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(value == nil ? Color.secondary : Color.primary)
        }
    }
}

struct SettingsSection: View {
    @Bindable var model: ProbeModel

    var body: some View {
        Section {
            Picker("Buffer", selection: $model.bufferBytes) {
                ForEach(ProbePlan.bufferChoices, id: \.self) { size in
                    Text(Format.bufferName(size)).tag(size)
                }
            }
            Toggle("Ask iPadOS not to cache reads (F_NOCACHE)", isOn: Binding(
                get: { model.readCache == .noCache },
                set: { model.readCache = $0 ? .noCache : .default }
            ))
        } header: {
            Text("Settings")
        } footer: {
            Text("F_NOCACHE is a request, not a guarantee, and the drive has its own cache. With it on or off, a matching read-back is not proof the bytes are on the media.")
        }
        .disabled(model.isRunning)
    }
}

struct SourceFilesSection: View {
    @Bindable var model: ProbeModel

    var body: some View {
        Section {
            if model.source == nil {
                Text("Choose a source folder to list its files.").foregroundStyle(.secondary)
            } else if model.isListing {
                ProgressView("Listing the source folder…")
            } else if model.sourceFiles.isEmpty {
                Text("No files found in the source folder.").foregroundStyle(.secondary)
            } else {
                HStack {
                    Button("Select all") { model.selected = Set(model.sourceFiles.map(\.id)) }
                    Spacer()
                    Button("Clear") { model.selected = [] }
                }
                .buttonStyle(.borderless)
                ForEach(model.sourceFiles) { file in
                    Button {
                        if model.selected.contains(file.id) {
                            model.selected.remove(file.id)
                        } else {
                            model.selected.insert(file.id)
                        }
                    } label: {
                        HStack {
                            Image(systemName: model.selected.contains(file.id) ? "checkmark.circle.fill" : "circle")
                            Text(file.relativePath)
                            Spacer()
                            Text(Format.bytes(file.size)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            if model.listingTruncated {
                Label("Only the first \(SourceListing.limit) files are listed.", systemImage: "exclamationmark.triangle")
            }
            ForEach(model.listingErrors, id: \.self) { error in
                Label(error, systemImage: "exclamationmark.triangle")
            }
        } header: {
            Text("Source files")
        } footer: {
            if !model.sourceFiles.isEmpty {
                Text("\(model.selectedFiles.count) of \(model.sourceFiles.count) selected, \(Format.bytes(model.selectedFiles.reduce(0) { $0 + $1.size })).")
            }
        }
        .disabled(model.isRunning)
    }
}

struct RunControlSection: View {
    @Bindable var model: ProbeModel

    var body: some View {
        Section("Run") {
            if model.isRunning {
                if let p = model.progress {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.fileCount == 0 || p.fileIndex == 0 ? p.phase.rawValue : "File \(p.fileIndex) of \(p.fileCount): \(p.fileName)")
                        Text(p.phase.rawValue).foregroundStyle(.secondary)
                        ProgressView(value: p.fraction)
                        Text("\(Format.bytes(p.bytesDone)) of \(Format.bytes(p.bytesTotal))")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ProgressView("Starting…")
                }
                Button("Cancel", role: .destructive) { model.cancel() }
            } else {
                Button("Copy \(model.selected.count) file\(model.selected.count == 1 ? "" : "s")") { model.start() }
                    .disabled(!model.problems.isEmpty)
                ForEach(model.problems, id: \.self) { problem in
                    Label(problem, systemImage: "info.circle")
                }
            }
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle")
            }
        }
    }
}

struct RunDetailSection: View {
    let title: String
    let run: RunRecord
    let store: RunStore

    var body: some View {
        Section {
            Row("Run", run.runID)
            Row("Started", Format.dayAndTime(run.startedAt))
            Row("Outcome", run.outcome.rawValue.capitalized)
            Row("Device", "\(run.device.model), \(run.device.systemName) \(run.device.systemVersion)")
            Row("App", "\(run.app.version) (build \(run.app.build))")
            Row("Buffer", Format.bufferName(run.settings.bufferBytes))
            Row("Read cache", run.settings.readCache == .noCache ? "F_NOCACHE requested" : "Default")
            Row("Run folder", run.runFolder)
            if let note = run.note {
                Label(note, systemImage: "exclamationmark.triangle")
            }
            ForEach(Array(run.files.enumerated()), id: \.offset) { _, file in
                FileResultView(file: file)
            }
            Text(run.assurance).font(.footnote).foregroundStyle(.secondary)
            ShareLink(item: store.fileURL(runID: run.runID)) {
                Label("Share this run's JSON", systemImage: "square.and.arrow.up")
            }
        } header: {
            Text(title)
        }
    }
}

struct FileResultView: View {
    let file: RunRecord.FileRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(file.sourcePath).bold()
            Text("\(file.destinationName), \(Format.bytes(file.bytes))").foregroundStyle(.secondary)
            if let error = file.error {
                Label(error, systemImage: "xmark.octagon")
            }
            Group {
                Text("Source read and hash: \(Format.rate(file.sourceReadAndHash))")
                Text("Source read only: \(Format.rate(file.sourceRead))")
                Text("Hash only: \(Format.rate(file.sourceHash))")
                Text("Write: \(Format.rate(file.write))")
                Text("fsync: \(Format.flush(file.fsync))")
                Text("F_FULLFSYNC: \(Format.flush(file.fullFsync))")
                if let rename = file.rename {
                    Text("Rename: \(Format.seconds(rename.seconds)), \(rename.result)")
                }
                Text("Read-back and hash (may be from cache): \(Format.rate(file.readBack))")
            }
            .font(.callout.monospacedDigit())
            switch file.hashesMatch {
            case .some(true):
                Label("Hashes match. Copied and hash-checked, not verified on the media.", systemImage: "checkmark.circle")
            case .some(false):
                Label("Hashes differ.", systemImage: "xmark.octagon")
            case .none:
                Label("Not hash-checked.", systemImage: "questionmark.circle")
            }
            if file.sourceMetadataChanged == true {
                Label("The source file's size or timestamps changed while it was read. The probe opened it read-only, so iPadOS or the file system wrote this.", systemImage: "exclamationmark.triangle")
            }
        }
        .padding(.vertical, 4)
    }
}

struct SavedRunsSection: View {
    @Bindable var model: ProbeModel

    var body: some View {
        Section {
            if model.savedRuns.isEmpty {
                Text("No runs saved yet.").foregroundStyle(.secondary)
            }
            ForEach(model.savedRuns) { run in
                NavigationLink {
                    Form { RunDetailSection(title: "Run \(run.runID)", run: run, store: model.store) }
                        .navigationTitle(Format.dayAndTime(run.startedAt))
                } label: {
                    VStack(alignment: .leading) {
                        Text("\(Format.dayAndTime(run.startedAt)): \(run.files.count) file\(run.files.count == 1 ? "" : "s"), \(run.outcome.rawValue)")
                        Text(run.runID).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
            if model.unreadableRuns > 0 {
                Label("\(model.unreadableRuns) saved run file(s) could not be read.", systemImage: "exclamationmark.triangle")
            }
        } header: {
            Text("Saved runs on this iPad")
        } footer: {
            Text("The newest \(RunStore.limit) runs are kept.")
        }
    }
}

#Preview {
    ContentView()
}
