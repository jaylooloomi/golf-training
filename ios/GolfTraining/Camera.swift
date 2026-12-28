import SwiftUI
import AVFoundation
import VideoToolbox

private struct EncodedFrame: TimedFrame {
    let data: CMSampleBuffer
    let ball: Ball?
    var timestamp: CMTime { CMSampleBufferGetPresentationTimeStamp(data) }
    var seconds: Double { timestamp.seconds }
    func droppingObservation() -> EncodedFrame { EncodedFrame(data: data, ball: nil) }
    var keyframe: Bool {
        let attachments = CMSampleBufferGetSampleAttachmentsArray(data, createIfNecessary: false)
        let first = (attachments as? [[CFString: Any]])?.first
        return first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
    }
}

private enum ClipExporter {
    // Compressed samples are remuxed, never decoded or re-encoded for storage.
    static func save(_ frames: [EncodedFrame], trigger: Double, club: String) throws -> (Shot, URL) {
        guard let first = frames.first, first.keyframe,
              let format = CMSampleBufferGetFormatDescription(first.data) else { throw PracticeError.encoding }
        try Storage.prepare()
        let url = Storage.temporary("mov")
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: url) } }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: format)
        input.mediaTimeScale = 60_000
        guard writer.canAdd(input) else { throw PracticeError.encoding }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? PracticeError.encoding }
        writer.startSession(atSourceTime: first.timestamp)
        var timeline: [Sample] = []
        for frame in frames {
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing, ProcessInfo.processInfo.systemUptime < deadline else {
                    writer.cancelWriting()
                    throw writer.error ?? PracticeError.encoding
                }
                Thread.sleep(forTimeInterval: 0.002)
            }
            guard input.append(frame.data) else { throw writer.error ?? PracticeError.encoding }
            timeline.append(Sample(time: CMTimeSubtract(frame.timestamp, first.timestamp).seconds, ball: frame.ball))
        }
        input.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        guard finished.wait(timeout: .now() + 8) == .success, writer.status == .completed else {
            writer.cancelWriting()
            throw writer.error ?? PracticeError.encoding
        }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        let shot = Shot(id: UUID(), date: Date(), club: club, source: .camera,
                        filename: "clip.mov", width: Int(dimensions.width), height: Int(dimensions.height),
                        frames: timeline, impact: trigger - first.timestamp.seconds)
        complete = true
        return (shot, url)
    }
}

enum CaptureEvent: Sendable {
    case ready(Int), detected, saving(UUID)
    case exported(UUID, Shot, URL), exportFailed(String)
    case failed(PracticeError)
}

typealias CaptureHandler = @MainActor @Sendable (CaptureEvent) -> Void

protocol CaptureEngine: AnyObject {
    var session: AVCaptureSession { get }
    func start(club: String, limit: Int, send: @escaping CaptureHandler)
    func stop()
}

/// All view state and library mutations stay on the main actor. Each start
/// receives a fresh ID, even while camera permission is still pending.
@MainActor
final class Camera: ObservableObject {
    private let engine: any CaptureEngine
    private let requestAccess: () async -> Bool
    private var attempt: UUID?
    private var pendingExport: UUID?
    var session: AVCaptureSession { engine.session }
    @Published private(set) var status = "啟動相機"
    @Published private(set) var rate = 0
    @Published private(set) var count = 0
    @Published private(set) var failure: PracticeError?

    convenience init() {
        self.init(engine: Recorder()) { await AVCaptureDevice.requestAccess(for: .video) }
    }

    init(engine: any CaptureEngine, requestAccess: @escaping () async -> Bool) {
        self.engine = engine
        self.requestAccess = requestAccess
    }

    func start(_ library: Library, limit: Int) async {
        guard attempt == nil else { return }
        let id = UUID()
        attempt = id
        pendingExport = nil
        rate = 0
        failure = nil
        status = "啟動相機"
        let allowed = await requestAccess()
        guard attempt == id else { return }
        guard !Task.isCancelled else { attempt = nil; return }
        guard allowed else { attempt = nil; failure = .denied; return }
        engine.start(club: library.club, limit: limit) { [weak self] event in
            // Finish saving a completed shot even if its camera view closed.
            // A delayed failure must never stop a later recording.
            let current = self?.attempt == id ? self : nil
            switch event {
            case .ready(let fps):
                current?.rate = fps
                current?.status = "等待擊球"
            case .detected:
                current?.pendingExport = nil
                current?.status = "已偵測擊球"
            case .saving(let key):
                current?.pendingExport = key
                current?.status = "儲存中"
            case .failed(let reason):
                current?.attempt = nil
                current?.failure = reason
            case .exported(let key, let shot, let url):
                do {
                    try library.save(shot, movie: url)
                } catch {
                    try? FileManager.default.removeItem(at: url)
                    library.error = error.localizedDescription
                    current?.interrupt()
                    return
                }
                guard let current else { return }
                current.count += 1
                if current.pendingExport == key {
                    current.pendingExport = nil
                    current.status = "等待擊球"
                }
            case .exportFailed(let message):
                library.error = message
                current?.interrupt()
            }
        }
    }

    func stop() {
        attempt = nil
        pendingExport = nil
        engine.stop()
    }

    func interrupt() {
        guard attempt != nil else { return }
        stop()
        failure = .interrupted
    }
}

/// The detector, capture session configuration and ring run on one serial
/// queue. Only immutable events cross to the main actor.
private final class Recorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, CaptureEngine {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "practice.camera", qos: .userInitiated)
    private let exporter = DispatchQueue(label: "practice.export", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private var encoder: VTCompressionSession?
    private var tracker: Tracker?
    private var ring = RollingVideo<EncodedFrame>()
    private var generation = UUID()
    private var fps = 0
    private var club = ""
    private var handler: CaptureHandler?

    func start(club: String, limit: Int, send: @escaping CaptureHandler) {
        queue.async {
            guard self.handler == nil else { return }
            self.handler = send
            self.club = club
            do {
                try Storage.prepare()
                try self.configure(limit: limit)
                self.session.startRunning()
                guard self.session.isRunning else { throw PracticeError.camera }
                let rate = self.fps
                DispatchQueue.main.async { send(.ready(rate)) }
            } catch { self.fail(error as? PracticeError ?? .camera) }
        }
    }

    func stop() { queue.async { self.reset() } }

    private func fail(_ reason: PracticeError) {
        let send = handler
        reset()
        DispatchQueue.main.async { send?(.failed(reason)) }
    }

    private func reset() {
        dispatchPrecondition(condition: .onQueue(queue))
        handler = nil
        generation = UUID()
        session.stopRunning()
        output.setSampleBufferDelegate(nil, queue: nil)
        if let encoder { VTCompressionSessionInvalidate(encoder) }
        encoder = nil
        tracker = nil
        ring = RollingVideo<EncodedFrame>()
    }

    private func configure(limit: Int) throws {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        else { throw PracticeError.camera }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        for previous in session.inputs { session.removeInput(previous) }
        for previous in session.outputs { session.removeOutput(previous) }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw PracticeError.camera }
        session.addInput(input)
        guard session.canAddOutput(output) else { throw PracticeError.camera }
        session.addOutput(output)
        session.sessionPreset = .inputPriority
        let choices = device.formats.filter {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return size.width == 1920 && size.height == 1080
        }
        let options = [120, 60, 30].filter { $0 <= limit }
        let matches = options.compactMap { rate -> (AVCaptureDevice.Format, Int)? in
            guard let format = choices.first(where: { mode in
                mode.videoSupportedFrameRateRanges.contains {
                    $0.minFrameRate <= Double(rate) && Double(rate) <= $0.maxFrameRate
                }
            }) else { return nil }
            return (format, rate)
        }
        guard let (format, rate) = matches.first else { throw PracticeError.camera }
        fps = rate
        try device.lockForConfiguration()
        device.activeFormat = format
        let interval = CMTime(value: 1, timescale: Int32(rate))
        device.activeVideoMinFrameDuration = interval
        device.activeVideoMaxFrameDuration = interval
        device.unlockForConfiguration()
        output.alwaysDiscardsLateVideoFrames = true
        guard output.availableVideoPixelFormatTypes.contains(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange),
              let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90)
        else { throw PracticeError.camera }
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        connection.videoRotationAngle = 90
        if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
        output.setSampleBufferDelegate(self, queue: queue)
    }

    private func prepareEncoder(width: Int, height: Int) throws {
        tracker = try Tracker(Rotation(width: width, height: height))
        let status = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height),
            codecType: kCMVideoCodecType_H264, encoderSpecification: nil, imageBufferAttributes: nil,
            compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &encoder)
        guard status == noErr, let encoder else { throw PracticeError.encoding }
        let options: [CFString: Any] = [
            kVTCompressionPropertyKey_RealTime: true,
            kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_MaxKeyFrameInterval: fps / 4,
            kVTCompressionPropertyKey_ExpectedFrameRate: fps,
            kVTCompressionPropertyKey_AverageBitRate: fps * 220_000
        ]
        guard VTSessionSetProperties(encoder, propertyDictionary: options as CFDictionary) == noErr,
              VTCompressionSessionPrepareToEncodeFrames(encoder) == noErr else { throw PracticeError.encoding }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard handler != nil, let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical: fail(.hot); return
        default: break
        }
        do {
            let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            let width = CVPixelBufferGetWidth(image)
            let height = CVPixelBufferGetHeight(image)
            if encoder == nil { try prepareEncoder(width: width, height: height) }
            guard let encoder, let tracker, tracker.rotation.width == width, tracker.rotation.height == height
            else { throw PracticeError.badFrame }
            let (ball, hit) = try tracker.read(image, at: time.seconds)
            let token = generation
            let status = VTCompressionSessionEncodeFrame(encoder, imageBuffer: image,
                presentationTimeStamp: time, duration: CMTime(value: 1, timescale: Int32(fps)),
                frameProperties: nil, infoFlagsOut: nil) { [weak self] error, flags, buffer in
                guard let self else { return }
                self.queue.async {
                    guard self.handler != nil, self.generation == token else { return }
                    guard error == noErr, !flags.contains(.frameDropped), let buffer else {
                        self.fail(.encoding)
                        return
                    }
                    self.accept(EncodedFrame(data: buffer, ball: ball), hit: hit)
                }
            }
            if status != noErr { fail(.encoding) }
        } catch { fail(error as? PracticeError ?? .camera) }
    }

    private func accept(_ frame: EncodedFrame, hit: Bool) {
        guard let send = handler else { return }
        let clip: (frames: [EncodedFrame], impact: Double)?
        do {
            let waiting = ring.impact == nil
            clip = try ring.append(frame, hit: hit, fps: fps)
            if waiting && ring.impact != nil {
                DispatchQueue.main.async { send(.detected) }
            }
        } catch { fail(.encoding); return }
        guard let clip else { return }
        let selected = club
        let key = UUID()
        DispatchQueue.main.async { send(.saving(key)) }
        exporter.async {
            do {
                let (shot, url) = try ClipExporter.save(clip.frames, trigger: clip.impact, club: selected)
                DispatchQueue.main.async { send(.exported(key, shot, url)) }
            } catch {
                let message = error.localizedDescription
                DispatchQueue.main.async { send(.exportFailed(message)) }
            }
        }
    }
}
