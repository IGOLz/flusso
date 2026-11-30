#if DEBUG
import Foundation

/// DEBUG-only launch hooks, for the simulator (whose microphone is often
/// unusable) and for checking the engine end to end:
///
/// - `-FlussoTranscribeWAV <path>`: after the model loads, transcribe a
///   16 kHz mono 16-bit WAV through the full pipeline and print
///   `FLUSSO_TRANSCRIPT: <text>` to stdout (and the log).
/// - `-FlussoFakeMicWAV <path>`: every dictation (in-app or from the
///   keyboard) uses this WAV instead of the recorded samples.
///
/// A relative path is resolved against the app's Documents folder.
enum TestHooks {
    static func run(model: AppModel) {
        let defaults = UserDefaults.standard
        if let path = defaults.string(forKey: "FlussoFakeMicWAV") {
            if let samples = WAV.read(resolve(path)) {
                model.session.fakeMicSamples = samples
                print("FLUSSO_FAKE_MIC: \(samples.count) samples")
            } else {
                print("FLUSSO_FAKE_MIC_ERROR: can't read \(path)")
            }
        }
        if let path = defaults.string(forKey: "FlussoTranscribeWAV") {
            Task { await transcribe(resolve(path), model: model) }
        }
    }

    private static func resolve(_ path: String) -> URL {
        path.hasPrefix("/") ? URL(filePath: path) : URL.documentsDirectory.appending(path: path)
    }

    private static func transcribe(_ url: URL, model: AppModel) async {
        guard let samples = WAV.read(url) else {
            print("FLUSSO_TRANSCRIPT_ERROR: can't read \(url.path) (16 kHz mono 16-bit WAV expected)")
            return
        }
        // Wait for the model (up to two minutes).
        for _ in 0..<1200 where model.transcriber.status == .loading || model.transcriber.status == .noModel {
            if model.transcriber.status == .noModel, !FileManager.default.fileExists(atPath: ModelStore.fileURL.path) { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        let start = Date()
        do {
            let text = try await model.transcriber.transcribe(samples)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            print("FLUSSO_TRANSCRIPT: \(text)")
            print("FLUSSO_TRANSCRIPT_STATS: \(String(format: "%.2f", Double(samples.count) / 16_000)) s audio in \(ms) ms, footprint \(MemoryFootprint.megabytes) MB")
            Log.engine.info("FLUSSO_TRANSCRIPT: \(text, privacy: .public) (\(ms) ms)")
        } catch {
            print("FLUSSO_TRANSCRIPT_ERROR: \(error.localizedDescription)")
        }
    }
}

/// 16 kHz mono 16-bit PCM WAV → float samples.
enum WAV {
    static func read(_ url: URL) -> [Float]? {
        guard let data = try? Data(contentsOf: url), data.count > 44,
              data.prefix(4) == Data("RIFF".utf8) else { return nil }
        var offset = 12
        var format: (channels: Int, rate: Int, bits: Int)?
        while offset + 8 <= data.count {
            let id = String(decoding: data[offset..<offset + 4], as: UTF8.self)
            let size = Int(data.uint32(at: offset + 4))
            let body = offset + 8
            if id == "fmt " {
                format = (Int(data.uint16(at: body + 2)), Int(data.uint32(at: body + 4)), Int(data.uint16(at: body + 14)))
            } else if id == "data", let format, format.bits == 16, format.rate == 16_000 {
                let end = min(data.count, body + size)
                var samples: [Float] = []
                samples.reserveCapacity((end - body) / 2 / format.channels)
                var i = body
                while i + 2 * format.channels <= end {
                    samples.append(Float(Int16(bitPattern: data.uint16(at: i))) / 32_768)
                    i += 2 * format.channels
                }
                return samples
            }
            offset = body + size + (size & 1)
        }
        return nil
    }
}

private extension Data {
    func uint16(at i: Int) -> UInt16 {
        UInt16(self[startIndex + i]) | UInt16(self[startIndex + i + 1]) << 8
    }

    func uint32(at i: Int) -> UInt32 {
        UInt32(uint16(at: i)) | UInt32(uint16(at: i + 2)) << 16
    }
}

enum MemoryFootprint {
    static var megabytes: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }
}
#endif
