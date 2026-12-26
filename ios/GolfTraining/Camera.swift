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

/// The session, detector and ring are confined to a single queue. Keeping compressed
/// keyframe groups avoids pinning camera-owned buffers between swings.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, ObservableObject {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "practice.camera", qos: .userInitiated)
    private let exporter = DispatchQueue(label: "practice.export", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private var encoder: VTCompressionSession?
    private var tracker: Tracker?
    private var ring = RollingVideo<EncodedFrame>()
    private var generation = UUID()
    private var fps = 0
    private var active = false
    private var club = ""
    private var library: Library?
    @Published private(set) var status = "啟動相機"
    @Published private(set) var rate = 0
    @Published private(set) var count = 0
    @Published private(set) var failure: PracticeError?

    @MainActor
    func start(_ library: Library, limit: Int) async {
        rate = 0
        failure = nil
        status = "啟動相機"
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard !Task.isCancelled else { return }
        guard allowed else { failure = .denied; return }
        let club = library.club
        queue.async {
            guard !self.active else { return }
            self.active = true
            self.club = club
            self.library = library
            do {
                try Storage.prepare()
                try self.configure(limit: limit)
                self.session.startRunning()
                guard self.session.isRunning else { throw PracticeError.camera }
                let rate = self.fps
                DispatchQueue.main.async {
                    self.rate = rate
                    self.status = "等待擊球"
                }
            } catch { self.fail(error as? PracticeError ?? .camera) }
        }
    }

    func stop() { queue.async { self.reset() } }
    func interrupt() {
        queue.async { if self.active { self.fail(.interrupted) } }
    }
    private func fail(_ reason: PracticeError) {
        reset()
        DispatchQueue.main.async { self.failure = reason }
    }

    private func reset() {
        active = false
        generation = UUID()
        session.stopRunning()
        output.setSampleBufferDelegate(nil, queue: nil)
        if let encoder { VTCompressionSessionInvalidate(encoder) }
        encoder = nil
        tracker = nil
        ring = RollingVideo<EncodedFrame>()
        library = nil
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
        guard active, let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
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
                    guard self.active, self.generation == token else { return }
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
        let clip: (frames: [EncodedFrame], impact: Double)?
        do {
            let waiting = ring.impact == nil
            clip = try ring.append(frame, hit: hit, fps: fps)
            if waiting && ring.impact != nil {
                DispatchQueue.main.async { self.status = "已偵測擊球" }
            }
        } catch { fail(.encoding); return }
        guard let clip, let library else { return }
        let selected = club
        DispatchQueue.main.async { self.status = "儲存中" }
        exporter.async {
            do {
                let (shot, url) = try ClipExporter.save(clip.frames, trigger: clip.impact, club: selected)
                DispatchQueue.main.async {
                    do {
                        try library.save(shot, movie: url)
                        self.count += 1
                        // Another swing may already be in its post-roll.
                        if self.status == "儲存中" { self.status = "等待擊球" }
                    } catch {
                        try? FileManager.default.removeItem(at: url)
                        library.error = error.localizedDescription
                        self.interrupt()
                    }
                }
            } catch {
                DispatchQueue.main.async { library.error = error.localizedDescription }
                self.interrupt()
            }
        }
    }
}
