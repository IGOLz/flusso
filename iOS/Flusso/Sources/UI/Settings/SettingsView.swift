import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                Toggle("Remove filler words", isOn: $settings.removeFillers)
                Toggle("Write numbers as digits", isOn: $settings.numbersAsDigits)
                Toggle("Keep history", isOn: $settings.keepHistory)
            } header: {
                Text("Dictation")
            } footer: {
                Text("Filler words are sounds like “uh” and “hmm”. Numbers work in English and Italian. History stays on this iPhone.")
            }

            Section {
                Picker("End session after", selection: $settings.sessionTimeout) {
                    ForEach(Settings.timeoutChoices, id: \.self) { minutes in
                        Text(Format.minutes(minutes)).tag(minutes)
                    }
                }
            } header: {
                Text("Keyboard session")
            } footer: {
                Text("While a session is active the microphone stays on in the background for Flusso Keyboard and the orange dot shows, until the session ends. Audio is only kept while you dictate, up to \(Format.recordingLimit) per dictation.")
            }

            Section("Vocabulary") {
                NavigationLink {
                    DictionaryView()
                } label: {
                    LabeledContent("Dictionary", value: "\(settings.dictionary.count)")
                }
                NavigationLink {
                    SnippetsView()
                } label: {
                    LabeledContent("Snippets", value: "\(settings.snippets.count)")
                }
            }

            Section("Speech model") {
                NavigationLink {
                    ModelView()
                } label: {
                    LabeledContent("Parakeet Ultra", value: modelSummary)
                }
            }

            Section("Help") {
                Button {
                    model.replayOnboarding()
                } label: {
                    Label("How Flusso works", systemImage: "questionmark.circle")
                }
                Link(destination: URL(string: "https://igolz.github.io/flusso/privacy.html")!) {
                    Label("Privacy policy", systemImage: "hand.raised")
                }
                Link(destination: URL(string: "https://github.com/IGOLz/flusso/issues")!) {
                    Label("Support", systemImage: "questionmark.bubble")
                }
            }

            Section {
                NavigationLink("Open-source licenses") { LicensesView() }
                LabeledContent("Version", value: Self.version)
            } header: {
                Text("About")
            } footer: {
                Text("Flusso is free and open source (MIT). Everything runs on your iPhone.")
            }
        }
        .navigationTitle("Settings")
    }

    private var modelSummary: String {
        switch model.models.state {
        case .ready: "Ready"
        case .downloading: "\(Int(model.models.progress * 100))%"
        case .verifying: "Checking…"
        case .missing: "Not downloaded"
        case .failed: "Failed"
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}

// MARK: - Speech model

struct ModelView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmDelete = false

    var body: some View {
        let models = model.models
        Form {
            Section {
                ModelStatusRow()
                if models.isDownloading {
                    Button("Cancel Download", role: .destructive) { models.cancelDownload() }
                }
            } footer: {
                Text("Parakeet Ultra recognizes 25 European languages and detects the language automatically. It runs entirely on your iPhone.")
            }

            Section {
                LabeledContent("Download size", value: Format.bytes(ModelStore.sizeBytes))
                if models.isReady, let size = models.sizeOnDisk {
                    LabeledContent("Size on disk", value: Format.bytes(size))
                }
                LabeledContent("Languages", value: "25")
            }

            Section {
                if models.isDeleting {
                    HStack {
                        ProgressView()
                        Text("Deleting…").foregroundStyle(.secondary)
                    }
                } else if models.isReady {
                    Button("Delete Speech Model", role: .destructive) { confirmDelete = true }
                } else if !models.isDownloading {
                    DownloadButton()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            } footer: {
                if !models.isReady {
                    Text("Use Wi-Fi: the download is \(Format.modelSize). It continues in the background.")
                }
            }

            Section("Languages") {
                Text(Languages.all.map(\.name).joined(separator: ", "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Speech Model")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete the speech model?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await model.deleteModel() }
            }
        } message: {
            Text("Flusso can't dictate until you download it again (\(Format.modelSize)).")
        }
        .alert("Couldn't delete the speech model",
               isPresented: Binding(get: { models.deleteError != nil }, set: { if !$0 { models.deleteError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(models.deleteError ?? "")
        }
    }
}

// MARK: - Dictionary

struct DictionaryView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: DictionaryEntry?
    @State private var adding = false

    var body: some View {
        let settings = model.settings
        List {
            Section {
                ForEach(settings.dictionary) { entry in
                    Button {
                        editing = entry
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.term).foregroundStyle(Color.primary)
                            if let spoken = entry.spokenAs, !spoken.isEmpty {
                                Text("Spoken as “\(spoken)”").font(.caption).foregroundStyle(Color.secondary)
                            }
                        }
                    }
                }
                .onDelete { settings.dictionary.remove(atOffsets: $0) }
            } footer: {
                Text("Names, brands and jargon Flusso should spell your way. Similar-sounding words are corrected automatically; add “spoken as” for words the model writes very differently.")
            }
        }
        .overlay {
            if settings.dictionary.isEmpty {
                ContentUnavailableView("No words yet", systemImage: "character.book.closed",
                                       description: Text("Add names and terms Flusso should always spell correctly."))
            }
        }
        .navigationTitle("Dictionary")
        .toolbar {
            Button("Add Word", systemImage: "plus") { adding = true }
        }
        .sheet(isPresented: $adding) {
            DictionaryEditor(entry: DictionaryEntry(term: "")) { settings.dictionary.append($0) }
        }
        .sheet(item: $editing) { entry in
            DictionaryEditor(entry: entry) { updated in
                if let index = settings.dictionary.firstIndex(where: { $0.id == updated.id }) {
                    settings.dictionary[index] = updated
                }
            }
        }
    }
}

private struct DictionaryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var entry: DictionaryEntry
    var onSave: (DictionaryEntry) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Word or phrase", text: $entry.term)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Spoken as (optional)", text: Binding(
                    get: { entry.spokenAs ?? "" },
                    set: { entry.spokenAs = $0.isEmpty ? nil : $0 }))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .navigationTitle(entry.term.isEmpty ? "New Word" : "Edit Word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.term = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(entry)
                        dismiss()
                    }
                    .disabled(entry.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Snippets

struct SnippetsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Snippet?
    @State private var adding = false

    var body: some View {
        let settings = model.settings
        List {
            Section {
                ForEach(settings.snippets) { snippet in
                    Button {
                        editing = snippet
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("“\(snippet.trigger)”").foregroundStyle(Color.primary)
                            Text(snippet.text).font(.caption).foregroundStyle(Color.secondary).lineLimit(2)
                        }
                    }
                }
                .onDelete { settings.snippets.remove(atOffsets: $0) }
            } footer: {
                Text("Say the trigger phrase and Flusso types the text instead: an address, a link, a signature.")
            }
        }
        .overlay {
            if settings.snippets.isEmpty {
                ContentUnavailableView("No snippets yet", systemImage: "text.badge.plus",
                                       description: Text("Say “my address” and Flusso types your full address."))
            }
        }
        .navigationTitle("Snippets")
        .toolbar {
            Button("Add Snippet", systemImage: "plus") { adding = true }
        }
        .sheet(isPresented: $adding) {
            SnippetEditor(snippet: Snippet(trigger: "", text: "")) { settings.snippets.append($0) }
        }
        .sheet(item: $editing) { snippet in
            SnippetEditor(snippet: snippet) { updated in
                if let index = settings.snippets.firstIndex(where: { $0.id == updated.id }) {
                    settings.snippets[index] = updated
                }
            }
        }
    }
}

private struct SnippetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var snippet: Snippet
    var onSave: (Snippet) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("When I say") {
                    TextField("Trigger, e.g. my address", text: $snippet.trigger)
                        .textInputAutocapitalization(.never)
                }
                Section("Type") {
                    TextField("Text", text: $snippet.text, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle(snippet.trigger.isEmpty ? "New Snippet" : "Edit Snippet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        snippet.trigger = snippet.trigger.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(snippet)
                        dismiss()
                    }
                    .disabled(Snippets.normalizedTrigger(snippet.trigger).isEmpty || snippet.text.isEmpty)
                }
            }
        }
    }
}

// MARK: - Licenses

struct LicensesView: View {
    private struct Item: Identifiable {
        let name: String
        let detail: String
        let url: String
        var id: String { name }
    }

    private let items = [
        Item(name: "Flusso", detail: "MIT License. Copyright (c) 2026 Alessandro Craciun.", url: "https://github.com/IGOLz/flusso"),
        Item(name: "transcribe.cpp", detail: "MIT License. Copyright (c) 2026 The transcribe.cpp authors.", url: "https://github.com/handy-computer/transcribe.cpp"),
        Item(name: "ggml", detail: "MIT License. Copyright (c) 2023-2026 The ggml authors.", url: "https://github.com/ggml-org/ggml"),
        Item(name: "miniz", detail: "MIT License. Copyright 2013-2014 RAD Game Tools and Valve Software. Copyright 2010-2014 Rich Geldreich and Tenacious Software LLC.", url: "https://github.com/richgel999/miniz"),
        Item(name: "llamafile sgemm", detail: "Matrix multiplication kernels in ggml. MIT License. Copyright 2024 Mozilla Foundation.", url: "https://github.com/Mozilla-Ocho/llamafile"),
        Item(name: "YaRN", detail: "Rotary embedding scaling in ggml. MIT License. Copyright (c) 2023 Jeffrey Quesnelle and Bowen Peng.", url: "https://github.com/jquesnelle/yarn"),
        Item(name: "Silero VAD", detail: "Voice activity detection model and code, bundled in the app. MIT License. Copyright (c) 2020-present Silero Team.", url: "https://github.com/snakers4/silero-vad"),
        Item(name: "Parakeet Ultra speech model",
             detail: "Flusso downloads the Q8_0 GGUF of Parakeet Ultra, unmodified, from handy-computer (revision 39eeb55). Converted to GGUF and quantized to Q8_0 by handy-computer. Post-trained by Moondream from NVIDIA's Parakeet TDT 0.6B v3. Licensed under Creative Commons Attribution 4.0 International (CC BY 4.0).",
             url: "https://huggingface.co/handy-computer/parakeet-ultra-gguf"),
        Item(name: "Moondream Parakeet Ultra", detail: "The model Flusso's speech model is converted from. CC BY 4.0.", url: "https://huggingface.co/moondream/parakeet-ultra"),
        Item(name: "NVIDIA Parakeet TDT 0.6B v3", detail: "The base model of Parakeet Ultra. CC BY 4.0.", url: "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3"),
        Item(name: "Creative Commons Attribution 4.0", detail: "The license of the speech models above.", url: "https://creativecommons.org/licenses/by/4.0/"),
    ]

    var body: some View {
        List {
            ForEach(items) { item in
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name).font(.headline)
                        Text(item.detail).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    if let url = URL(string: item.url) {
                        Link(item.url, destination: url).font(.footnote)
                    }
                }
            }
            Section {
                Text(Self.mitText).font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("MIT License")
            }
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }

    static let mitText = """
    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}
