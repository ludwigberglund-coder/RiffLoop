#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

@main
struct RiffLoopApp: App {
    @StateObject private var model = StudioModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            StudioView(model: model)
                .environment(\.locale, Locale(identifier: model.preferences.english ? "en" : "sv"))
                .onAppear { model.start() }
                .onChange(of: phase, initial: true) { _, value in
                    if value != .inactive { model.setActive(value == .active) }
                }
                .fileImporter(isPresented: $model.importing,
                              allowedContentTypes: [UTType(exportedAs: "se.riffloop.project")]) { result in
                    switch result {
                    case .success(let file): model.loadArchive(file)
                    case .failure(let error): model.message = error.localizedDescription
                    }
                }
                .sheet(item: $model.share) { files in
                    ActivitySheet(urls: files.urls)
                }
                .alert("Riff Loop", isPresented: Binding(get: { model.message != nil },
                                                        set: { if !$0 { model.message = nil } })) {
                    Button("OK") { model.message = nil }
                } message: { Text(model.message ?? "") }
        }
    }
}

struct ActivitySheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            if let parent = urls.first?.deletingLastPathComponent(), UUID(uuidString: parent.lastPathComponent) != nil {
                try? FileManager.default.removeItem(at: parent)
            }
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
