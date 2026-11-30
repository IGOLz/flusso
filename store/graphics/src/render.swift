#!/usr/bin/env swift
// Renders HTML pages to PNGs of an exact pixel size with WebKit (no browser).
// Usage: swift store/graphics/src/render.swift <width> <height> <page.html> <out.png> [<page.html> <out.png> ...]
import AppKit
import WebKit

let args = CommandLine.arguments
guard args.count >= 5, (args.count - 3) % 2 == 0, let w = Int(args[1]), let h = Int(args[2]) else {
    FileHandle.standardError.write("usage: render.swift <width> <height> <page.html> <out.png> ...\n".data(using: .utf8)!)
    exit(2)
}
let width = w
let height = h
var jobs: [(URL, URL)] = []
for i in stride(from: 3, to: args.count, by: 2) {
    jobs.append((URL(fileURLWithPath: args[i]).standardizedFileURL, URL(fileURLWithPath: args[i + 1]).standardizedFileURL))
}

final class Renderer: NSObject, WKNavigationDelegate {
    let width: Int
    let height: Int
    let view: WKWebView
    var jobs: [(URL, URL)]
    var current: (URL, URL)?

    init(jobs: [(URL, URL)], width: Int, height: Int) {
        self.jobs = jobs
        self.width = width
        self.height = height
        view = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        super.init()
        view.navigationDelegate = self
    }

    func next() {
        guard !jobs.isEmpty else { exit(0) }
        let job = jobs.removeFirst()
        current = job
        view.loadFileURL(job.0, allowingReadAccessTo: URL(fileURLWithPath: "/"))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Let images decode and fonts settle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.snapshot() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("failed: \(error)")
        exit(1)
    }

    func snapshot() {
        let config = WKSnapshotConfiguration()
        config.rect = NSRect(x: 0, y: 0, width: width, height: height)
        config.snapshotWidth = NSNumber(value: width)
        config.afterScreenUpdates = true
        view.takeSnapshot(with: config) { image, error in
            guard let image, let (_, out) = self.current else {
                print("snapshot failed: \(String(describing: error))")
                exit(1)
            }
            // Exact pixel size, opaque (no alpha channel: App Store rule), sRGB.
            let (width, height) = (self.width, self.height)
            var rect = CGRect(x: 0, y: 0, width: width, height: height)
            guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil),
                  let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                print("no image")
                exit(1)
            }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            let flat = ctx.makeImage()!
            try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
            let dest = CGImageDestinationCreateWithURL(out as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, flat, nil)
            guard CGImageDestinationFinalize(dest) else { print("write failed"); exit(1) }
            print(out.path)
            self.next()
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
let renderer = Renderer(jobs: jobs, width: width, height: height)
window.contentView = renderer.view
// On screen (an off-screen window isn't painted) but practically invisible.
window.alphaValue = 0.01
window.ignoresMouseEvents = true
window.setFrameOrigin(NSPoint(x: 0, y: 0))
window.orderFrontRegardless()
renderer.next()
app.run()
