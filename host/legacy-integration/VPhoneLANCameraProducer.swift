import AppKit
import CoreGraphics
import Foundation
import ImageIO

/// LAN JPEG source for the host's existing VM camera-vsock producer.
/// Add this file to the host vphone-cli target beside VPhoneFrameProducer.swift.
/// The camera server then transports these BGRA frames to guest vsock port 1338.
private final class VPhoneLANCameraFetchResult: @unchecked Sendable {
    private let lock = NSLock()
    private var storedData: Data?
    private var storedSequence: String?
    private var storedStatus = 0

    func set(data: Data?, sequence: String?, status: Int) {
        lock.lock()
        storedData = data
        storedSequence = sequence
        storedStatus = status
        lock.unlock()
    }

    func get() -> (Data?, String?, Int) {
        lock.lock()
        defer { lock.unlock() }
        return (storedData, storedSequence, storedStatus)
    }
}

final class VPhoneLANCameraProducer: VPhoneFrameProducer, @unchecked Sendable {
    private let frameURL: URL
    private let token: String
    private let width: Int
    private let height: Int
    private let bytesPerRow: Int
    private var lastSequence: String?
    private let lock = NSLock()

    init(frameURL: URL, token: String,
         width: Int = 1280, height: Int = 720) {
        self.frameURL = frameURL
        self.token = token
        self.width = width
        self.height = height
        self.bytesPerRow = ((width * 4) + 15) & ~15
    }

    func nextFrame() -> VPhoneCameraFrame? {
        var request = URLRequest(url: frameURL,
                                 cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 1.5)
        request.httpMethod = "GET"
        request.setValue(token, forHTTPHeaderField: "X-VPhone-Token")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let semaphore = DispatchSemaphore(value: 0)
        let fetchResult = VPhoneLANCameraFetchResult()
        let task = URLSession.shared.dataTask(with: request) { data, response, _ in
            let http = response as? HTTPURLResponse
            fetchResult.set(
                data: data,
                sequence: http?.value(forHTTPHeaderField: "X-Sequence"),
                status: http?.statusCode ?? 0
            )
            semaphore.signal()
        }
        task.resume()
        guard semaphore.wait(timeout: .now() + 2.0) == .success else {
            task.cancel()
            return nil
        }
        let (receivedData, receivedSequence, responseCode) = fetchResult.get()
        guard responseCode == 200,
              let data = receivedData,
              let sequence = receivedSequence else { return nil }

        lock.lock()
        let isNewFrame = sequence != lastSequence
        if isNewFrame { lastSequence = sequence }
        lock.unlock()
        guard isNewFrame,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }

        var pixels = Data(count: bytesPerRow * height)
        let rendered = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress,
                  let context = CGContext(
                    data: base,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue |
                        CGBitmapInfo.byteOrder32Little.rawValue
                  ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0,
                                           width: width, height: height))
            return true
        }
        guard rendered else { return nil }

        return VPhoneCameraFrame(
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            timestampNS: UInt64(ProcessInfo.processInfo.systemUptime * 1_000_000_000),
            pixels: pixels
        )
    }
}
