import AVFAudio
import Foundation

protocol WaveformExtracting {
    func samples(from url: URL, count: Int) throws -> [Float]
}

struct WaveformExtractor: WaveformExtracting {
    func samples(from url: URL, count: Int) throws -> [Float] {
        guard count > 0 else { return [] }
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(file.length)
        ) else { return [] }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return [] }

        let frameCount = Int(buffer.frameLength)
        let framesPerBucket = max(1, frameCount / count)
        var result: [Float] = []
        result.reserveCapacity(count)
        for bucket in 0..<count {
            let start = bucket * framesPerBucket
            if start >= frameCount { result.append(0); continue }
            let end = min(frameCount, start + framesPerBucket)
            var peak: Float = 0
            for frame in start..<end { peak = max(peak, abs(channel[frame])) }
            result.append(peak)
        }
        let maximum = result.max() ?? 1
        return maximum > 0 ? result.map { min(1, $0 / maximum) } : result
    }
}
