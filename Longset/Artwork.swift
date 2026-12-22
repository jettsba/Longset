import AppKit
import CoreImage.CIFilterBuiltins

/// A thumbnail and what the interface takes from it.
struct Artwork {
    /// The full 16:9 picture.
    let image: NSImage
    /// The middle of it, for Control Center and the record label.
    let square: NSImage
    /// A tiny blurred copy, stretched over the window as its background.
    let ambient: NSImage
    /// How much to darken the background for white text to stay readable.
    let scrim: Double

    static func load(for video: Video) async -> Artwork? {
        for url in video.thumbnails {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
            if let artwork = await Task.detached(operation: { make(from: data) }).value { return artwork }
        }
        return nil
    }

    private static func make(from data: Data) -> Artwork? {
        guard let source = NSBitmapImageRep(data: data)?.cgImage else { return nil }
        // The smaller sizes are 4:3 with black bars above and below.
        let wide = crop(source, ratio: 16.0 / 9)
        let square = crop(wide, ratio: 1)

        let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
        let input = CIImage(cgImage: square)
        let small = input.transformed(by: .init(scaleX: 48 / input.extent.width, y: 48 / input.extent.height))
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = small.clampedToExtent()
        blur.radius = 7
        let color = CIFilter.colorControls()
        color.inputImage = blur.outputImage
        color.saturation = 1.5
        let frame = CGRect(x: 0, y: 0, width: 48, height: 48)
        guard let output = color.outputImage, let ambient = context.createCGImage(output, from: frame) else { return nil }

        // Control Center copies it on every change, so it gets no more than it shows.
        let side = 600.0
        let scaled = input.transformed(by: .init(scaleX: side / input.extent.width, y: side / input.extent.height))
        let cover = context.createCGImage(scaled, from: CGRect(x: 0, y: 0, width: side, height: side)) ?? square

        return Artwork(image: image(wide), square: image(cover), ambient: image(ambient),
                       scrim: min(0.72, 0.22 + brightness(of: output, in: frame, context) * 0.75))
    }

    private static func crop(_ image: CGImage, ratio: Double) -> CGImage {
        let width = Double(image.width), height = Double(image.height)
        let size = width / height > ratio ? CGSize(width: height * ratio, height: height) : CGSize(width: width, height: width / ratio)
        let origin = CGPoint(x: (width - size.width) / 2, y: (height - size.height) / 2)
        return image.cropping(to: CGRect(origin: origin, size: size).integral) ?? image
    }

    private static func image(_ image: CGImage) -> NSImage {
        NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    private static func brightness(of image: CIImage, in frame: CGRect, _ context: CIContext) -> Double {
        let average = CIFilter.areaAverage()
        average.inputImage = image
        average.extent = frame
        guard let output = average.outputImage else { return 0.5 }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return (0.299 * Double(pixel[0]) + 0.587 * Double(pixel[1]) + 0.114 * Double(pixel[2])) / 255
    }
}
