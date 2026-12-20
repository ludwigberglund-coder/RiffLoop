import Foundation

extension StudioModel {
    func refreshSpace() {
        let volume = FileManager.default.temporaryDirectory
        freeBytes = Int64((try? volume.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity ?? 0)
    }

    func updateList() {
        projects.removeAll { $0.id == project.id }
        projects.insert(project, at: 0)
    }

    func scheduleSave(immediate: Bool) {
        revision += 1
        saved = false
        updateList()
        saveTask?.cancel()
        if immediate { flush(); return }
        saveTask = Task {
            do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
            flush()
        }
    }

    func flush() {
        saveTask?.cancel()
        guard !saved else { return }
        let version = revision
        var item = project
        item.modified = Date()
        let snapshot = item
        disk.async { [store, clips] in
            let result = Result { try store.save(snapshot, clips: clips) }
            DispatchQueue.main.async {
                guard self.revision == version else { return }
                switch result {
                case .success:
                    self.saved = true
                    if let i = self.projects.firstIndex(where: { $0.id == snapshot.id }) {
                        self.projects[i] = snapshot
                    }
                case .failure(let error):
                    self.message = self.t("Kunde inte spara. ", "Unable to save. ") + error.localizedDescription
                }
            }
        }
    }

    /// Switching the current project is transactional. A failed save keeps the old session open.
    private func transact<T>(_ operation: @escaping (ProjectStore) throws -> T,
                             completion: @escaping (T) -> Void) {
        guard !busy else { return }
        busy = true
        saveTask?.cancel()
        let needsSave = !saved
        let version = revision
        disk.async { [store, clips, project] in
            let result = Result {
                if needsSave {
                    var item = project
                    item.modified = Date()
                    try store.save(item, clips: clips)
                }
                return try operation(store)
            }
            DispatchQueue.main.async {
                self.busy = false
                guard self.revision == version else { return }
                switch result {
                case .success(let value):
                    self.saved = true
                    completion(value)
                case .failure(let error): self.message = error.localizedDescription
                }
                self.refreshSpace()
            }
        }
    }

    func restore() {
        let last = defaults.string(forKey: "current").flatMap(UUID.init(uuidString:))
        transact({ store -> ([Project], (Project, [UUID: Clip])?) in
            let all = try store.list().sorted { $0.modified > $1.modified }
            let selected = all.first { $0.id == last } ?? all.first
            return (all, selected.flatMap { try? store.load($0.id) })
        }) { [self] all, loaded in
            projects = all
            if let loaded { install(loaded.0, clips: loaded.1, saved: true) }
            else {
                if !all.isEmpty {
                    message = t("Kunde inte läsa senaste projektet. Övriga projekt finns i biblioteket.",
                                "Couldn't read the last project. Other projects are available in the library.")
                }
                install(project, clips: [:], saved: false)
            }
        }
    }

    func newProject() {
        transact({ _ in () }) { [self] in
            let name = t("Nytt riff ", "New riff ") + String(projects.count + 1)
            install(Project(name: name, sampleRate: preferences.sampleRate), clips: [:], saved: false)
        }
    }

    func open(_ id: UUID) {
        guard id != project.id else { return }
        transact({ try $0.load(id) }) { [self] value in
            install(value.0, clips: value.1, saved: true)
        }
    }

    func delete(_ id: UUID) {
        let next = projects.first { $0.id != id }?.id
        let current = id == project.id
        transact({ store -> (Project, [UUID: Clip])? in
            let replacement = try current ? next.map { try store.load($0) } : nil
            try store.delete(id)
            return replacement
        }) { [self] replacement in
            projects.removeAll { $0.id == id }
            if current {
                let fresh = Project(name: t("Mitt riff", "My riff"), sampleRate: preferences.sampleRate)
                install(replacement?.0 ?? fresh, clips: replacement?.1 ?? [:], saved: replacement != nil)
            }
        }
    }

    func duplicate(_ id: UUID) {
        let suffix = t(" kopia", " copy")
        transact({ store -> Project in
            var (item, audio) = try store.load(id)
            item.id = UUID()
            item.modified = Date()
            item.name = String(item.name.prefix(64)) + suffix
            try store.save(item, clips: audio)
            return item
        }) { [self] item in projects.insert(item, at: 0) }
    }

    func rename(_ id: UUID, to name: String) {
        let value = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !value.isEmpty else { return }
        edit(id) { $0.name = value }
    }

    func favorite(_ id: UUID) { edit(id) { $0.favorite.toggle() } }

    private func edit(_ id: UUID, _ action: (inout Project) -> Void) {
        if id == project.id {
            var next = project
            action(&next)
            commit(next)
        } else if var item = projects.first(where: { $0.id == id }) {
            action(&item)
            item.modified = Date()
            let snapshot = item
            transact({ try $0.save(snapshot, clips: [:]) }) { [self] in
                projects.removeAll { $0.id == id }
                projects.insert(snapshot, at: 0)
            }
        }
    }

    func export(_ kind: ExportKind, id: UUID? = nil) {
        guard !busy else { return }
        busy = true
        disk.async { [store, project, clips] in
            let result = Result {
                if let id, id != project.id {
                    let (other, data) = try store.load(id)
                    return try AudioExport.write(kind, project: other, clips: data)
                }
                return try AudioExport.write(kind, project: project, clips: clips)
            }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let files): self.share = ShareFiles(urls: files)
                case .failure(let error): self.message = error.localizedDescription
                }
            }
        }
    }

    func importProject() { importing = true }
    func loadArchive(_ url: URL) {
        transact({ store in
            let item = try store.importArchive(url)
            return try store.load(item.id)
        }) { [self] value in install(value.0, clips: value.1, saved: true) }
    }
}
