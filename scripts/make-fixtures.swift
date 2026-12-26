// Makes the sample library used by the tests and the simulator run, from the CC0 photos in Fixtures/photos.
// usage: swift scripts/make-fixtures.swift <output folder>
import AVFoundation
import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let photos = URL(fileURLWithPath: "Fixtures/photos")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let context = CIContext()
let stamp = DateFormatter(); stamp.locale = Locale(identifier: "en_US_POSIX"); stamp.dateFormat = "yyyy:MM:dd HH:mm:ss"

func write(_ image: CGImage, _ name: String, _ date: String, quality: Double = 0.9, screenshot: Bool = false) {
    let type = name.hasSuffix("png") ? UTType.png : .jpeg
    let to = CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL, type.identifier as CFString, 1, nil)!
    var exif: [CFString: Any] = [kCGImagePropertyExifDateTimeOriginal: date, kCGImagePropertyExifDateTimeDigitized: date]
    if screenshot { exif[kCGImagePropertyExifUserComment] = "Screenshot" }
    CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: quality,
        kCGImagePropertyExifDictionary: exif, kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: date]] as CFDictionary)
    precondition(CGImageDestinationFinalize(to))
}

/// One "take" of a scene: zoom, drift, tilt and light change the way they do between shots in a burst.
func take(_ id: String, long: CGFloat = 2016, zoom: CGFloat = 1, dx: CGFloat = 0, dy: CGFloat = 0, tilt: CGFloat = 0, light: CGFloat = 0, blur: CGFloat = 0) -> CGImage {
    let source = CIImage(contentsOf: photos.appendingPathComponent(id + ".jpg"))!
    let e = source.extent, k = long / max(e.width, e.height)
    let frame = CGRect(x: 0, y: 0, width: (e.width * k).rounded(), height: (e.height * k).rounded())
    var t = CGAffineTransform(translationX: frame.midX + dx * frame.width, y: frame.midY + dy * frame.height)
    t = t.rotated(by: tilt * .pi / 180).scaledBy(x: k * zoom, y: k * zoom).translatedBy(x: -e.midX, y: -e.midY)
    var image = source.clampedToExtent().transformed(by: t, highQualityDownsample: true)
    if light != 0 { image = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": light]) }
    if blur > 0 { image = image.applyingGaussianBlur(sigma: blur * long / 1000) }
    return context.createCGImage(image, from: frame)!
}

func daysAgo(_ days: Int, _ clock: String) -> String {
    let day = Calendar.current.date(byAdding: .day, value: -days, to: Date())!
    return stamp.string(from: day).prefix(10) + " " + clock
}

// A burst of four; the third is soft, the second is the clean one.
write(take("W7T1J6B7DM", zoom: 1.05, dx: 0.02, light: -0.15, blur: 1.2), "cake-1.jpg", daysAgo(6, "18:04:10"))
write(take("W7T1J6B7DM", zoom: 1.04), "cake-2.jpg", daysAgo(6, "18:04:12"))
write(take("W7T1J6B7DM", zoom: 1.07, dx: -0.02, tilt: 1.5, blur: 3), "cake-3.jpg", daysAgo(6, "18:04:13"))
write(take("W7T1J6B7DM", zoom: 1.1, dy: 0.02, tilt: -1, light: 0.2, blur: 0.8), "cake-4.jpg", daysAgo(6, "18:04:17"))
write(take("4VZJQM2IVS", zoom: 1.05, dx: 0.03, blur: 1.5), "cat-1.jpg", daysAgo(13, "09:31:02"))
write(take("4VZJQM2IVS", zoom: 1.08, dx: -0.02, light: 0.1), "cat-2.jpg", daysAgo(13, "09:31:09"))
write(take("4VZJQM2IVS", zoom: 1.15, dy: 0.03, tilt: 2, blur: 0.8), "cat-3.jpg", daysAgo(13, "09:31:20"))
write(take("BU3MUUEWMU", zoom: 1.06, dx: 0.02), "daisies-1.jpg", daysAgo(41, "13:12:40"))
write(take("BU3MUUEWMU", zoom: 1.12, dx: -0.03, light: -0.2, blur: 1), "daisies-2.jpg", daysAgo(41, "13:13:05"))
// Copies: the same picture saved twice, and once more as the small version a chat app keeps.
let tower = take("Y98XKZNQ63")
write(tower, "tower.jpg", daysAgo(48, "20:15:00"))
write(tower, "tower-saved-again.jpg", daysAgo(47, "08:02:00"), quality: 0.8)
let city = take("KDOIQSH4ZW")
write(city, "city.jpg", daysAgo(75, "21:40:00"))
write(take("KDOIQSH4ZW", long: 1280), "city-from-chat.jpg", daysAgo(74, "10:20:00"), quality: 0.6)
// Two different meals an hour apart are not "similar". Singles stay alone.
write(take("K5SKTOQN0U"), "pasta.jpg", daysAgo(20, "19:05:00"))
write(take("0CAMWFFE17"), "penne.jpg", daysAgo(20, "19:09:00"))
write(take("TZFYQJ18EK"), "dahlia.jpg", daysAgo(43, "11:00:00"))
write(take("WPOWZBGDTU"), "lake.jpg", daysAgo(80, "17:30:00"))
write(take("E4DIVBGUHS"), "succulents.jpg", daysAgo(102, "15:20:00"))
write(take("AMXMQQWNQJ"), "shore.jpg", daysAgo(110, "20:44:00"))
// Blurry.
write(take("030TCBJQ8C", blur: 10), "blurry-desk.jpg", daysAgo(21, "10:11:00"))
write(take("WPOWZBGDTU", zoom: 1.3, blur: 14), "blurry-lake.jpg", daysAgo(79, "18:02:00"))

func screenshot(_ name: String, _ date: String, _ title: String, _ lines: [String], _ hue: CGFloat) {
    let w = 1170, h = 2532
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(gray: 0.97, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    func text(_ s: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat, _ gray: CGFloat, bold: Bool = false) {
        let font = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size, nil)!
        let a = CFAttributedStringCreate(nil, s as CFString, [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: gray, alpha: 1)] as CFDictionary)!
        c.textPosition = CGPoint(x: x, y: y); CTLineDraw(CTLineCreateWithAttributedString(a), c)
    }
    text("9:41", 48, 80, 2410, 0, bold: true); text(title, 96, 60, 2180, 0, bold: true)
    for (i, line) in lines.enumerated() {
        let y = CGFloat(1960 - i * 230)
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.addPath(CGPath(roundedRect: CGRect(x: 50, y: y - 60, width: 1070, height: 200), cornerWidth: 36, cornerHeight: 36, transform: nil)); c.fillPath()
        c.setFillColor(CGColor(red: hue, green: 0.55, blue: 1 - hue, alpha: 1)); c.fillEllipse(in: CGRect(x: 90, y: y - 10, width: 100, height: 100))
        text(line, 50, 230, y + 24, 0.15)
    }
    write(c.makeImage()!, name, date, screenshot: true)
}
screenshot("screenshot-1.png", daysAgo(3, "08:12:00"), "Groceries", ["Oat milk", "Two lemons", "Rye bread", "Coffee beans"], 0.9)
screenshot("screenshot-2.png", daysAgo(16, "12:45:00"), "Gate B14", ["Boards 1:05 PM", "Seat 22A", "Group 3"], 0.2)
screenshot("screenshot-3.png", daysAgo(50, "22:30:00"), "Wi-Fi", ["Network: Cedar House", "Ask at the desk"], 0.5)
screenshot("screenshot-4.png", daysAgo(90, "07:20:00"), "Bus times", ["Line 12, 7:31", "Line 12, 7:46", "Line 9, 7:52", "Line 12, 8:01"], 0.7)

func movie(_ name: String, _ id: String, seconds: Int, size: CGSize, bitrate: Int, date: Date) async throws {
    let url = out.appendingPathComponent(name)
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let when = AVMutableMetadataItem()
    when.identifier = .quickTimeMetadataCreationDate
    when.value = ISO8601DateFormatter().string(from: date) as NSString
    when.dataType = kCMMetadataBaseDataType_UTF8 as String
    writer.metadata = [when]
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoAllowFrameReorderingKey: false]])
    let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height])
    writer.add(video)
    precondition(writer.startWriting()); writer.startSession(atSourceTime: .zero)
    let still = CIImage(contentsOf: photos.appendingPathComponent(id + ".jpg"))!
    let grain = CIFilter(name: "CIRandomGenerator")!.outputImage!
        .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.14)])
    for frame in 0..<(seconds * 30) {
        while !video.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 3_000_000) }
        let k = max(size.width / still.extent.width, size.height / still.extent.height) * (1.05 + CGFloat(frame) * 0.0006)
        let base = still.transformed(by: CGAffineTransform(scaleX: k, y: k))
        let noisy = grain.transformed(by: CGAffineTransform(translationX: CGFloat(-frame * 37 % 400), y: CGFloat(-frame * 53 % 400))).composited(over: base)
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pixels.pixelBufferPool!, &buffer)
        context.render(noisy.cropped(to: CGRect(origin: .zero, size: size)), to: buffer!)
        pixels.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
    }
    video.markAsFinished()
    await writer.finishWriting()
    precondition(writer.status == .completed, "\(String(describing: writer.error))")
}
func ago(_ days: Double) -> Date { Date(timeIntervalSinceNow: -86_400 * days) }
try await movie("video-traffic.mov", "KDOIQSH4ZW", seconds: 14, size: .init(width: 1920, height: 1080), bitrate: 28_000_000, date: ago(75))
try await movie("video-shore.mov", "AMXMQQWNQJ", seconds: 9, size: .init(width: 1920, height: 1080), bitrate: 24_000_000, date: ago(110))
try await movie("video-clip.mov", "BU3MUUEWMU", seconds: 3, size: .init(width: 1280, height: 720), bitrate: 4_000_000, date: ago(41))
// The same people as SampleContacts in the app: true duplicates, a maybe, and one landline shared by two people.
let cards: [[String]] = [
    ["N:Delgado;Rosa;;;", "FN:Rosa Delgado", "ORG:Northside Clinic", "TEL;type=CELL:(415) 555-0134", "EMAIL:rosa@example.com"],
    ["N:;Rosa;;;", "FN:Rosa", "TEL;type=CELL:+1 415 555 0134", "ADR;type=HOME:;;12 Alder Lane;Oakland;CA;;", "BDAY:1990-04-09"],
    ["N:Nair;Priya;;;", "FN:Priya Nair", "TEL;type=CELL:646-555-0110", "EMAIL:priya@example.com"],
    ["N:Nair;P.;;;", "FN:P. Nair", "EMAIL:Priya@Example.com"],
    ["N:Marsh;Theo;;;", "FN:Theo Marsh", "TEL;type=CELL:212-555-0187"],
    ["N:Marsh;Theo;;;", "FN:Theo Marsh", "EMAIL:theo.marsh@example.com"],
    ["N:Okafor;June;;;", "FN:June Okafor", "TEL;type=HOME:503-555-0162"],
    ["N:Okafor;Walter;;;", "FN:Walter Okafor", "TEL;type=HOME:503-555-0162"]]
try cards.map { (["BEGIN:VCARD", "VERSION:3.0"] + $0 + ["END:VCARD", ""]).joined(separator: "\r\n") }.joined()
    .write(to: out.appendingPathComponent("contacts.vcf"), atomically: true, encoding: .utf8)
print("wrote", try FileManager.default.contentsOfDirectory(atPath: out.path).count, "files")
