import Foundation

/// One tracker per video (or per arming cycle). No simulator metadata is consulted.
final class Tracker {
    private let engine: OpaquePointer
    let rotation: Rotation
    private var rotated: [UInt8]

    init(_ rotation: Rotation) throws {
        self.rotation = rotation
        guard let handle = gt_create(Int32(rotation.width), Int32(rotation.height)) else {
            throw PracticeError.badFrame
        }
        engine = handle
        rotated = rotation.identity ? [] : [UInt8](repeating: 0, count: rotation.width * rotation.height)
    }
    deinit { gt_destroy(engine) }

    func step(_ luma: UnsafePointer<UInt8>, stride: Int, time: Double) throws -> (Ball?, Bool) {
        var x: Float = 0
        var y: Float = 0
        let status: Int32
        if rotation.identity {
            status = gt_step(engine, luma, Int32(stride), time, &x, &y)
        } else {
            status = rotated.withUnsafeMutableBufferPointer { bytes in
                rotation.copy(luma, stride: stride, into: bytes.baseAddress!)
                return gt_step(engine, bytes.baseAddress, Int32(rotation.width), time, &x, &y)
            }
        }
        guard status >= 0 else { throw PracticeError.badFrame }
        return (status == 0 ? nil : Ball(x: Double(x), y: Double(y)), status == 2)
    }
}
