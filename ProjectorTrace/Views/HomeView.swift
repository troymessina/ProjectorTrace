import SwiftUI
import PhotosUI
import ARKit
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var session: TraceSession
    @State private var pickerItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var activeMode: TraceMode?
    @State private var errorMessage: String?

    private let arSupported = ARWorldTrackingConfiguration.isSupported

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    previewCard
                    importSection
                    modeSection
                    tipsSection
                }
                .padding()
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Projector Trace")
        }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task { await loadPhoto(item) }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.image]) { result in
            loadFile(result)
        }
        .fullScreenCover(item: $activeMode) { mode in
            TraceScreen(mode: mode)
                .environmentObject(session)
        }
        .alert("Couldn't open image", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Sections

    private var previewCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemBackground))
            if let image = session.displayImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(12)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 48))
                    Text("Choose an image to trace")
                }
                .foregroundStyle(.secondary)
            }
            if session.isProcessing {
                ProgressView().controlSize(.large)
            }
        }
        .frame(height: 280)
    }

    private var importSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Image").font(.headline)
            HStack(spacing: 12) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("Photos", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    showFileImporter = true
                } label: {
                    Label("Files", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    if let image = UIPasteboard.general.image {
                        session.setImage(image)
                    } else {
                        errorMessage = "There is no image on the clipboard."
                    }
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)

            if session.preparedImage != nil {
                Picker("Style", selection: $session.filter) {
                    ForEach(TraceFilter.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Trace").font(.headline)
            ModeButton(title: "Camera Trace",
                       subtitle: "See the image over your paper through the camera. Best with the device on a stand.",
                       systemImage: "camera.viewfinder") { activeMode = .camera }
            ModeButton(title: "AR Trace",
                       subtitle: arSupported
                           ? "Pin the image to the table or wall so it stays put while you move the device."
                           : "Needs a device that supports ARKit world tracking.",
                       systemImage: "arkit") { activeMode = .ar }
                .disabled(!arSupported)
            ModeButton(title: "Lightbox",
                       subtitle: "Turn the screen into a light table: lay thin paper on it and trace.",
                       systemImage: "lightbulb") { activeMode = .lightbox }
        }
        .disabled(session.displayImage == nil)
    }

    private var tipsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tips").font(.headline)
            Text("• Use \"Lines\" style for photos: it turns them into outlines that are easier to trace.")
            Text("• Lock the image once it's lined up so stray touches don't move it.")
            Text("• In Lightbox mode, turn on Guided Access (Settings → Accessibility) to fully block touches.")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Loading

    private func loadPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = "That photo format isn't supported."
                return
            }
            session.setImage(image)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                session.setImage(image)
            } else {
                errorMessage = "That file isn't an image this app can read."
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }
}

private struct ModeButton: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.title)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
    }
}
