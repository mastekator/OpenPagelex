// Makes the PDFs to check the reading of pages with. All the words are made up.
//
//   swift tool/pdf_samples.swift [folder]
//
// Without a folder it makes a new temporary one. Delete the files afterwards: big.pdf takes more
// than 200 MB, and PDFs never get into the repository.
import AppKit
import PDFKit

let folder =
  CommandLine.arguments.count > 1
  ? URL(fileURLWithPath: CommandLine.arguments[1])
  : FileManager.default.temporaryDirectory.appendingPathComponent("pdf-samples-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

let a4 = CGSize(width: 595, height: 842)
let spread = CGSize(width: 1190, height: 842)
let words = ["ralumo", "tisk", "bevora", "hin mado", "želuna", "corpat", "ossiry", "danke-lo"]

func write(_ text: String, size: CGFloat, at point: CGPoint) {
  (text as NSString).draw(
    at: point, withAttributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.black])
}

/// A title with the number of the page and a list of made-up words, `left` points from the edge.
func drawPage(_ number: Int, left: CGFloat = 60) {
  write("Lesson \(number)", size: 40, at: CGPoint(x: left, y: 740))
  for (i, word) in words.enumerated() {
    write("\(word) — word \(number * 10 + i)", size: 20, at: CGPoint(x: left, y: 660 - CGFloat(i) * 40))
  }
  write("page \(number)", size: 12, at: CGPoint(x: left, y: 40))
}

func inContext(_ context: CGContext, _ draw: () -> Void) {
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
  draw()
  NSGraphicsContext.current = nil
}

func make(
  _ name: String, pages: Int, size: CGSize = a4, info: [CFString: Any] = [:],
  draw: (Int, CGContext) -> Void
) {
  var box = CGRect(origin: .zero, size: size)
  let url = folder.appendingPathComponent(name)
  let context = CGContext(url as CFURL, mediaBox: &box, info as CFDictionary)!
  for number in 1...pages {
    autoreleasepool {
      context.beginPDFPage(nil)
      draw(number, context)
      context.endPDFPage()
    }
  }
  context.closePDF()
}

func text(_ number: Int, _ context: CGContext) { inContext(context) { drawPage(number) } }

/// The page as a scanner gives it: one picture with the grain of paper, never the same twice.
func scan(_ number: Int, _ context: CGContext) {
  let (width, height) = (1240, 1754)
  var grain = [UInt8](repeating: 0, count: width * height)
  arc4random_buf(&grain, grain.count)
  let gray = CGColorSpaceCreateDeviceGray()
  let paper = CGImage(
    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width, space: gray,
    bitmapInfo: [], provider: CGDataProvider(data: Data(grain) as CFData)!, decode: nil,
    shouldInterpolate: false, intent: .defaultIntent)!
  let page = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: gray,
    bitmapInfo: CGImageAlphaInfo.none.rawValue)!
  let whole = CGRect(x: 0, y: 0, width: width, height: height)
  page.setFillColor(gray: 1, alpha: 1)
  page.fill(whole)
  page.setAlpha(0.15)
  page.draw(paper, in: whole)
  page.setAlpha(1)
  page.scaleBy(x: CGFloat(width) / a4.width, y: CGFloat(height) / a4.height)
  inContext(page) { drawPage(number) }
  let jpeg = NSBitmapImageRep(cgImage: page.makeImage()!)
    .representation(using: .jpeg, properties: [.compressionFactor: 0.5])!
  let image = CGImage(
    jpegDataProviderSource: CGDataProvider(data: jpeg as CFData)!, decode: nil, shouldInterpolate: true,
    intent: .defaultIntent)!
  context.draw(image, in: CGRect(origin: .zero, size: a4))
}

make("plain.pdf", pages: 12, draw: text)
make("scan.pdf", pages: 6, draw: scan)
make("big.pdf", pages: 500, draw: scan)
make("password.pdf", pages: 3, info: [kCGPDFContextUserPassword: "made-up", kCGPDFContextOwnerPassword: "owner"], draw: text)
make(
  "no-copying.pdf", pages: 3,
  info: [kCGPDFContextOwnerPassword: "owner", kCGPDFContextAllowsCopying: false], draw: text)
make("spread.pdf", pages: 3, size: spread) { number, context in
  inContext(context) {
    drawPage(number * 2)
    drawPage(number * 2 + 1, left: 655)
  }
}
make("blank-page.pdf", pages: 3) { number, context in if number != 2 { text(number, context) } }

// The second page is marked as turned to the right, and has to be shown so.
let turned = PDFDocument(url: folder.appendingPathComponent("plain.pdf"))!
turned.page(at: 1)!.rotation = 90
turned.write(to: folder.appendingPathComponent("rotated.pdf"))

let whole = try Data(contentsOf: folder.appendingPathComponent("scan.pdf"))
try whole.prefix(whole.count / 2).write(to: folder.appendingPathComponent("damaged.pdf"))

for file in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() {
  let size = try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(file).path)[.size]!
  print("\(folder.path)/\(file): \(size) bytes")
}
