//
//  PosterBevel.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 30.10.2026.
//

import ImageIO
import os
import simd
import SwiftUI
import UniformTypeIdentifiers

struct PosterBevel<S: Shape>: View {
    let shape: S
    let id: String
    let size: CGSize
    let radius: CGFloat
    let depth: CGFloat
    let strength: CGFloat
    let tilt: SIMD2<Float>
    let posterSize: CGSize
    let origin: CGPoint

    @Environment(\.displayScale) private var displayScale
    @State private var baked: Baked?

    var body: some View {
        let key = key
        ZStack {
            if let map = baked?.key == key ? baked?.map : PosterBevelMaps.cached(key) {
                shape
                    .fill(.white)
                    .colorEffect(ShaderLibrary.posterBevel(.image(Image(decorative: map, scale: 1)), .float2(size),
                                                           .float2(tilt.x, tilt.y), .float(strength),
                                                           .float2(posterSize), .float2(origin)))
            }
        }
        .frame(width: size.width, height: size.height)
        .task(id: key) {
            if let cached = PosterBevelMaps.cached(key) {
                baked = Baked(key: key, map: cached)
                return
            }
            let path = PosterBevelMaps.Outline(path: shape.path(in: CGRect(origin: .zero, size: size)).cgPath)
            guard let map = await PosterBevelMaps.map(for: key, outline: path) else { return }
            baked = Baked(key: key, map: map)
        }
    }

    private var key: PosterBevelMaps.Key {
        PosterBevelMaps.Key(id: id, size: size, radius: radius, depth: depth, scale: displayScale)
    }

    private struct Baked {
        let key: PosterBevelMaps.Key
        let map: CGImage
    }
}

enum PosterBevelMaps {
    struct Key: Hashable, Sendable {
        let id: String
        let size: CGSize
        let radius: CGFloat
        let depth: CGFloat
        let scale: CGFloat

        var name: NSString { "sdf1|\(id)|\(size.width)x\(size.height)|\(radius)|\(depth)|\(scale)" as NSString }
    }

    struct Outline: @unchecked Sendable {
        let path: CGPath
    }

    private nonisolated(unsafe) static let maps = NSCache<NSString, CGImage>()
    private nonisolated static let inFlight = OSAllocatedUnfairLock(initialState: [Key: Task<CGImage?, Never>]())

    nonisolated static func cached(_ key: Key) -> CGImage? {
        if let map = maps.object(forKey: key.name) { return map }
        guard let map = load(key) else { return nil }
        maps.setObject(map, forKey: key.name)
        return map
    }

    nonisolated static func map(for key: Key, outline: Outline) async -> CGImage? {
        let task = inFlight.withLock { running in
            if let task = running[key] { return task }
            let task = Task<CGImage?, Never>.detached(priority: .userInitiated) {
                if let map = load(key) {
                    maps.setObject(map, forKey: key.name)
                    return map
                }
                let map = bake(outline.path, key: key)
                if let map {
                    maps.setObject(map, forKey: key.name)
                    store(map, key: key)
                }
                return map
            }
            running[key] = task
            return task
        }
        let map = await task.value
        inFlight.withLock { $0[key] = nil }
        return map
    }

    // MARK: Disk Cache

    private nonisolated static var directory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PosterBevels", isDirectory: true)
    }

    private nonisolated static func file(for key: Key) -> URL {
        let name = Data((key.name as String).utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return directory.appendingPathComponent(name).appendingPathExtension("png")
    }

    private nonisolated static func load(_ key: Key) -> CGImage? {
        guard let data = try? Data(contentsOf: file(for: key)),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private nonisolated static func store(_ map: CGImage, key: Key) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(file(for: key) as CFURL,
                                                                UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, map, nil)
        CGImageDestinationFinalize(destination)
    }

    // MARK: Baking

    private nonisolated static func bake(_ path: CGPath, key: Key) -> CGImage? {
        let width = Int((key.size.width * key.scale).rounded(.up))
        let height = Int((key.size.height * key.scale).rounded(.up))
        guard width > 2, height > 2 else { return nil }
        let padded = (width: width + 2, height: height + 2)
        let radius = Float(key.radius * key.scale)
        let distance = edgeDistances(path, width: padded.width, height: padded.height,
                                     scale: key.scale, cutoff: radius + 1)
        func at(_ x: Int, _ y: Int) -> Float { distance[(y + 1) * padded.width + x + 1] }
        let depth = Float(key.depth)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                pixels[i] = 128
                pixels[i + 1] = 128
                let d = max(at(x, y), 0)
                guard d < radius else { continue }
                let gx = at(x + 1, y) - at(x - 1, y)
                let gy = at(x, y + 1) - at(x, y - 1)
                let pull = (gx * gx + gy * gy).squareRoot()
                guard pull > 1e-3 else { continue }
                let rise = 1 - d / radius
                let slope = rise / (Float(key.radius) * max((1 - rise * rise).squareRoot(), 0.15))
                let tangent = SIMD2(-gx, -gy) / pull * slope * depth
                let normal = simd_normalize(SIMD3(tangent.x, tangent.y, 1))
                pixels[i] = UInt8(clamping: Int(((normal.x * 0.5 + 0.5) * 255).rounded()))
                pixels[i + 1] = UInt8(clamping: Int(((normal.y * 0.5 + 0.5) * 255).rounded()))
                pixels[i + 2] = 255
            }
        }

        return pixels.withUnsafeMutableBytes { buffer in
            CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
        }
    }

    // MARK: Distance Field

    private struct Segment {
        let start: SIMD2<Float>
        let end: SIMD2<Float>
    }

    private nonisolated static func edgeDistances(_ path: CGPath, width: Int, height: Int,
                                                  scale: CGFloat, cutoff: Float) -> [Float] {
        let segments = pathSegments(path, scale: scale)
        var squared = [Float](repeating: cutoff * cutoff, count: width * height)
        for segment in segments {
            let lowerX = max(0, Int((min(segment.start.x, segment.end.x) - cutoff).rounded(.down)))
            let upperX = min(width - 1, Int((max(segment.start.x, segment.end.x) + cutoff).rounded(.up)))
            let lowerY = max(0, Int((min(segment.start.y, segment.end.y) - cutoff).rounded(.down)))
            let upperY = min(height - 1, Int((max(segment.start.y, segment.end.y) + cutoff).rounded(.up)))
            guard lowerX <= upperX, lowerY <= upperY else { continue }
            let delta = segment.end - segment.start
            let lengthSquared = simd_length_squared(delta)
            for y in lowerY...upperY {
                for x in lowerX...upperX {
                    let point = SIMD2(Float(x), Float(y))
                    let t = lengthSquared > 0
                        ? simd_clamp(simd_dot(point - segment.start, delta) / lengthSquared, 0, 1)
                        : 0
                    let offset = point - (segment.start + delta * t)
                    let squaredDistance = simd_length_squared(offset)
                    let index = y * width + x
                    squared[index] = min(squared[index], squaredDistance)
                }
            }
        }
        var signed = [Float](repeating: cutoff, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let index = y * width + x
                guard squared[index] < cutoff * cutoff else { continue }
                let point = CGPoint(x: (CGFloat(x) - 0.5) / scale, y: (CGFloat(y) - 0.5) / scale)
                let distance = squared[index].squareRoot()
                signed[index] = path.contains(point, using: .winding) ? distance : -distance
            }
        }
        return signed
    }

    private nonisolated static func pathSegments(_ path: CGPath, scale: CGFloat) -> [Segment] {
        var segments: [Segment] = []
        var current = SIMD2<Float>.zero
        var subpathStart = current
        let point = { (value: CGPoint) in
            SIMD2(Float(value.x * scale + 0.5), Float(value.y * scale + 0.5))
        }
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint:
                current = point(element.points[0])
                subpathStart = current
            case .addLineToPoint:
                let next = point(element.points[0])
                appendSegment(from: current, to: next, into: &segments)
                current = next
            case .addQuadCurveToPoint:
                let control = point(element.points[0])
                let next = point(element.points[1])
                flattenQuad(current, control, next, depth: 0, into: &segments)
                current = next
            case .addCurveToPoint:
                let first = point(element.points[0])
                let second = point(element.points[1])
                let next = point(element.points[2])
                flattenCubic(current, first, second, next, depth: 0, into: &segments)
                current = next
            case .closeSubpath:
                appendSegment(from: current, to: subpathStart, into: &segments)
                current = subpathStart
            default:
                break
            }
        }
        return segments
    }

    private nonisolated static func flattenQuad(_ p0: SIMD2<Float>, _ p1: SIMD2<Float>, _ p2: SIMD2<Float>,
                                                depth: Int, into segments: inout [Segment]) {
        guard depth < 16, flatness(p1, from: p0, to: p2) > 0.05 else {
            appendSegment(from: p0, to: p2, into: &segments)
            return
        }
        let p01 = (p0 + p1) / 2
        let p12 = (p1 + p2) / 2
        let middle = (p01 + p12) / 2
        flattenQuad(p0, p01, middle, depth: depth + 1, into: &segments)
        flattenQuad(middle, p12, p2, depth: depth + 1, into: &segments)
    }

    private nonisolated static func flattenCubic(_ p0: SIMD2<Float>, _ p1: SIMD2<Float>,
                                                 _ p2: SIMD2<Float>, _ p3: SIMD2<Float>,
                                                 depth: Int, into segments: inout [Segment]) {
        guard depth < 16, max(flatness(p1, from: p0, to: p3), flatness(p2, from: p0, to: p3)) > 0.05 else {
            appendSegment(from: p0, to: p3, into: &segments)
            return
        }
        let p01 = (p0 + p1) / 2
        let p12 = (p1 + p2) / 2
        let p23 = (p2 + p3) / 2
        let p012 = (p01 + p12) / 2
        let p123 = (p12 + p23) / 2
        let middle = (p012 + p123) / 2
        flattenCubic(p0, p01, p012, middle, depth: depth + 1, into: &segments)
        flattenCubic(middle, p123, p23, p3, depth: depth + 1, into: &segments)
    }

    private nonisolated static func flatness(_ point: SIMD2<Float>, from start: SIMD2<Float>,
                                             to end: SIMD2<Float>) -> Float {
        let line = end - start
        let length = simd_length(line)
        guard length > 1e-6 else { return simd_length(point - start) }
        let offset = point - start
        return abs(line.x * offset.y - line.y * offset.x) / length
    }

    private nonisolated static func appendSegment(from start: SIMD2<Float>, to end: SIMD2<Float>,
                                                  into segments: inout [Segment]) {
        guard simd_length_squared(end - start) > 0 else { return }
        segments.append(Segment(start: start, end: end))
    }
}
