// CLI adapter for the very same Swift Tracker and Rotation as the iOS target.
// stdin is little-endian Double PTS, then width*height bytes of row-major luma.
import Foundation

struct Replay: Encodable {
    var samples = [Sample]()
    var hits = [Double]()
}

let width = Int(CommandLine.arguments[1])!
let height = Int(CommandLine.arguments[2])!
let rotated = CommandLine.arguments.count > 3
let orientation = try rotated
    ? Rotation(width: height, height: width, a: 0, b: 1, c: -1, d: 0)
    : Rotation(width: width, height: height)
let tracker = try Tracker(orientation)
var pixels = [UInt8](repeating: 0, count: width * height)
var time = 0.0
var output = Replay()
var imported = ImportedHit()
while fread(&time, 8, 1, stdin) == 1 {
    let (ball, triggered) = try pixels.withUnsafeMutableBufferPointer { data -> (Ball?, Bool) in
        guard fread(data.baseAddress!, 1, data.count, stdin) == data.count else {
            throw PracticeError.badFrame
        }
        return try tracker.step(data.baseAddress!, stride: rotated ? height : width, time: time)
    }
    if triggered { try imported.register(at: time); output.hits.append(time) }
    output.samples.append(Sample(time: time, ball: ball))
}
FileHandle.standardOutput.write(try JSONEncoder().encode(output))
