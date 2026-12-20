import SwiftUI

struct ProjectLibrary: View {
    @ObservedObject var model: StudioModel
    let export: (ExportKind, UUID) -> Void
    let loadArchive: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var sort = 0
    @State private var selected: Project?
    @State private var proposedName = ""
    @State private var renaming = false
    @State private var deleting = false

    private var results: [Project] {
        model.projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted {
                if sort == 1 { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                if sort == 2, $0.favorite != $1.favorite { return $0.favorite }
                return $0.modified > $1.modified
            }
    }

    var body: some View {
        List {
            Section {
                Button {
                    dismiss()
                    model.newProject()
                } label: {
                    Label(model.t("Nytt projekt", "New project"), systemImage: "plus.circle.fill")
                }
                Button(action: loadArchive) {
                    Label(model.t("Importera projektarkiv", "Import project archive"), systemImage: "square.and.arrow.down")
                }
            }
            Section {
                Picker(model.t("Sortera", "Sort"), selection: $sort) {
                    Text(model.t("Senaste", "Latest")).tag(0)
                    Text("A–Z").tag(1)
                    Text(model.t("Favoriter", "Favorites")).tag(2)
                }.pickerStyle(.segmented)
                ForEach(results) { project in
                    row(project)
                }
            }
        }
        .navigationTitle(model.t("Projekt", "Projects"))
        .searchable(text: $query, prompt: model.t("Sök projekt", "Search projects"))
        .alert(model.t("Byt namn", "Rename"), isPresented: $renaming) {
            TextField(model.t("Namn", "Name"), text: $proposedName)
            Button(model.t("Spara", "Save")) {
                if let selected { model.rename(selected.id, to: proposedName) }
            }.disabled(proposedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(model.t("Avbryt", "Cancel"), role: .cancel) {}
        }
        .alert(model.t("Radera projektet permanent?", "Permanently delete this project?"), isPresented: $deleting) {
            Button(model.t("Radera", "Delete"), role: .destructive) {
                if let selected { model.delete(selected.id) }
            }
            Button(model.t("Avbryt", "Cancel"), role: .cancel) {}
        } message: { Text(selected?.name ?? "") }
    }

    private func row(_ project: Project) -> some View {
        HStack(spacing: 0) {
            Button {
                dismiss()
                if project.id != model.project.id { model.open(project.id) }
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(project.name).font(.headline).lineLimit(1)
                        if project.id == model.project.id { Image(systemName: "checkmark").foregroundStyle(Ink.mint) }
                    }
                    Text(project.modified, style: .relative).font(.caption).foregroundStyle(Ink.muted)
                    if let first = project.tracks.first {
                        PeakEnvelope(peaks: first.waveform, color: Ink.track(first.color)).frame(height: 26)
                        Text("\(project.tracks.count) × \(loopTime(project.duration))   ·   \(Int(project.currentBPM.rounded())) BPM   \(project.key)")
                            .font(.caption.monospacedDigit()).foregroundStyle(Ink.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .padding(.vertical, 6)
            }.buttonStyle(TouchStyle())
            ToolButton(project.favorite ? "star.fill" : "star", model.t("Favorit", "Favorite"),
                       color: project.favorite ? .yellow : Ink.muted, size: 16) { model.favorite(project.id) }
            Menu {
                Button(model.t("Byt namn", "Rename"), systemImage: "pencil") {
                    selected = project
                    proposedName = project.name
                    renaming = true
                }
                Button(model.t("Duplicera", "Duplicate"), systemImage: "plus.square.on.square") {
                    model.duplicate(project.id)
                }
                Menu(model.t("Exportera", "Export")) {
                    ExportView(model: model) { export($0, project.id) }
                }.disabled(project.tracks.isEmpty)
                Button(model.t("Radera", "Delete"), systemImage: "trash", role: .destructive) {
                    selected = project
                    deleting = true
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44)
            }.buttonStyle(.borderless)
        }
    }
}

struct ExportView: View {
    @ObservedObject var model: StudioModel
    let export: (ExportKind) -> Void

    var body: some View {
        Group {
            Button("WAV", systemImage: "waveform") { export(.wav) }
            Button("M4A", systemImage: "music.note") { export(.m4a) }
            Button(model.t("Separata spår", "Separate tracks"), systemImage: "square.stack.3d.up") { export(.stems) }
            Button(model.t("Projektarkiv", "Project archive"), systemImage: "archivebox") { export(.archive) }
        }
    }
}
