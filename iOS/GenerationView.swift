import SwiftUI
#if canImport(ReachKit)
import ReachKit
#endif
import PhotosUI
import Photos
import AVKit
import UniformTypeIdentifiers

/// Integration test interface. The Stud0Gen product UI is developed in Stud0Gen.
struct GenerationView: View {
    @ObservedObject var client: ReachServiceClient
    @State private var modelID = ""
    @State private var prompt = ""
    @State private var negativePrompt = ""
    @State private var width = 512
    @State private var height = 512
    @State private var frames = 1
    @State private var steps = 4
    @State private var guidance = 1.0
    @State private var seed = "42"
    @State private var photo: PhotosPickerItem?
    @State private var reference: Data?
    @State private var localError: String?
    @State private var showFiles = false
    @State private var confirmClear = false
    @State private var savingToPhotos = false
    @State private var savedToPhotos = false
    var disconnect: (() -> Void)? = nil
    private var selected: ReachRemoteModel? { client.models.first { $0.id == modelID } }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Stud0Gen integration test. Generation runs on your Mac; keep it awake with Reach running.").font(.callout).foregroundStyle(.secondary)
                    Text(client.message).font(.callout).accessibilityIdentifier("service-status")
                    Button("Refresh access and models") { Task { await client.refresh() } }.disabled(client.working)
                }
                if let request = client.request {
                    Section("Current job") {
                        Text(request.prompt)
                        Text("Job \(request.id.uuidString)").font(.caption).textSelection(.enabled)
                        if let job = client.job {
                            Text(job.state).font(.headline)
                            Text(job.detail).font(.callout)
                            if let queue = job.queuePosition { Text("Queue position: \(queue)") }
                            if let elapsed = job.elapsed { Text("Elapsed: \(Int(elapsed)) seconds") }
                            if !job.isTerminal { ProgressView().accessibilityLabel("Generation in progress") }
                            if job.hasResult {
                                Button("Download result") { Task { await client.download() } }.disabled(client.working)
                            }
                            Button(job.isTerminal ? "New generation" : "Queue another generation") { client.newJob() }.disabled(client.working)
                        }
                        if client.job == nil {
                            Button("Clear pending request", role: .destructive) { confirmClear = true }.disabled(client.working)
                        }
                        if client.job?.isTerminal != true {
                            Button("Resume this job") { Task { await client.resume() } }.disabled(client.working || !client.authorized)
                            Button("Cancel on Mac", role: .destructive) { Task { await client.cancel() } }.disabled(client.working || !client.authorized)
                        }
                    }
                } else if client.authorized {
                    Section("Generate") {
                        Picker("Model", selection: $modelID) { ForEach(client.models) { Text($0.name).tag($0.id) } }
                        TextField("Describe what to create", text: $prompt, axis: .vertical).lineLimit(3...8)
                        TextField("Negative prompt (optional)", text: $negativePrompt, axis: .vertical)
                        Stepper("Width: \(width)", value: $width, in: 128...2048, step: 64)
                        Stepper("Height: \(height)", value: $height, in: 128...2048, step: 64)
                        if selected?.mediaKind == "video" { Stepper("Frames: \(frames)", value: $frames, in: 1...257) }
                        Stepper("Steps: \(steps)", value: $steps, in: 1...100)
                        HStack { Text("Guidance"); TextField("Guidance", value: $guidance, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                        TextField("Seed", text: $seed).keyboardType(.numberPad)
                        if selected?.supportsInputImage == true {
                            PhotosPicker(selection: $photo, matching: .images) { Label("Choose reference photo", systemImage: "photo") }
                            Button("Choose reference file") { showFiles = true }
                            if let reference, let image = UIImage(data: reference) {
                                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180)
                                Button("Remove reference", role: .destructive) { self.reference = nil; photo = nil }
                            }
                        }
                        Button("Generate on Mac") {
                            guard let seed = UInt32(seed) else { localError = "Enter a seed from 0 to 4294967295."; return }
                            let value = ReachGenerationRequest(modelID: modelID, prompt: prompt, negativePrompt: negativePrompt,
                                width: width, height: height, frames: frames, steps: steps, guidance: guidance, seed: seed,
                                referenceID: reference == nil || selected?.supportsInputImage != true ? nil : UUID())
                            Task { await client.generate(value, reference: value.referenceID == nil ? nil : reference) }
                        }.disabled(client.working || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selected == nil)
                    }.disabled(client.working)
                }
                if !client.history.isEmpty {
                    Section("Your Mac jobs") {
                        ForEach(client.history) { summary in
                            Button { client.selectJob(summary) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(summary.request.prompt).lineLimit(2)
                                    Text("\(summary.request.modelID) · \(summary.job.state)").font(.caption).foregroundStyle(.secondary)
                                }
                            }.disabled(client.working)
                        }
                    }
                }
                if !client.references.isEmpty {
                    Section("Staged references on Mac") {
                        Text("Up to 16 references, 20 MB each. Unused uploads expire after a day; completed references after seven days. Active jobs keep their references.").font(.caption).foregroundStyle(.secondary)
                        ForEach(client.references) { info in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(client.history.first(where: { $0.request.referenceID == info.id })?.request.prompt ?? (info.complete ? "Uploaded reference" : "Incomplete upload")).lineLimit(1)
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(info.bytes), countStyle: .file)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if info.inUse { Text("In use").font(.caption).foregroundStyle(.secondary) }
                                else { Button("Delete", role: .destructive) { Task { await client.deleteReference(info.id) } }.disabled(client.working) }
                            }
                        }
                    }
                }
                if let result = client.result {
                    Section("Saved result") {
                        if result.pathExtension == "png", let image = UIImage(contentsOfFile: result.path) {
                            Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("Generated image")
                        } else { VideoPlayer(player: AVPlayer(url: result)).frame(height: 240) }
                        ShareLink(item: result) { Label("Share result", systemImage: "square.and.arrow.up") }
                        Button {
                            Task { await saveToPhotos(result) }
                        } label: {
                            Label(savingToPhotos ? "Saving to Photos…" : "Save to Photos", systemImage: "photo.badge.arrow.down")
                        }.disabled(savingToPhotos)
                    }
                }
                if let localError { Section { Text(localError).foregroundStyle(.red) } }
            }
            .confirmationDialog("Clear local tracking?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear pending request", role: .destructive) { client.clearPendingRequest() }
            } message: {
                Text("A job already accepted by your Mac may still be running. Resume first after a lost connection. Clearing removes this device's saved request and does not cancel the Mac job.")
            }
            .alert("Saved to Photos", isPresented: $savedToPhotos) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your result was added to your photo library.")
            }
            .navigationTitle("Stud0Gen")
            .toolbar { if let disconnect { ToolbarItem(placement: .topBarTrailing) { Button("Disconnect", action: disconnect) } } }
            .task {
                await client.refresh()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    await client.poll()
                }
            }
            .onChange(of: client.models.map(\.id)) { _, ids in if !ids.contains(modelID), let first = ids.first { modelID = first } }
            .onChange(of: modelID) { _, _ in
                if let selected { width = selected.defaultWidth; height = selected.defaultHeight; frames = selected.defaultFrames; steps = selected.defaultSteps; guidance = selected.defaultGuidance }
                reference = nil; photo = nil
            }
            .onChange(of: photo) { _, item in
                Task {
                    do { if let data = try await item?.loadTransferable(type: Data.self) { loadReference(data) } }
                    catch { localError = "Could not load this photo." }
                }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
                do {
                    let url = try result.get(); let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size <= 20 * 1024 * 1024 else { localError = "Reference must be at most 20 MB."; return }
                    loadReference(try Data(contentsOf: url))
                } catch { localError = "Could not open this reference." }
            }
        }
    }
    @MainActor
    private func saveToPhotos(_ result: URL) async {
        guard !savingToPhotos else { return }
        savingToPhotos = true
        localError = nil
        defer { savingToPhotos = false }
        let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard authorization == .authorized || authorization == .limited else {
            localError = "To save this result, allow adding photos in Settings for this app. You can also use Share result to save it to Files."
            return
        }
        do {
            let resourceType: PHAssetResourceType = result.pathExtension.lowercased() == "png" ? .photo : .video
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                let asset = PHAssetCreationRequest.forAsset()
                asset.addResource(with: resourceType, fileURL: result, options: nil)
            }
            savedToPhotos = true
        } catch {
            localError = "Could not save to Photos: \(error.localizedDescription)"
        }
    }
    private func loadReference(_ data: Data) {
        guard data.count <= 20 * 1024 * 1024, let image = UIImage(data: data),
              image.size.width <= 8192, image.size.height <= 8192,
              let png = image.pngData(), png.count <= 20 * 1024 * 1024 else { localError = "Choose an image under 20 MB and 8192 pixels per edge."; return }
        reference = png; localError = nil
    }
}
