import Flutter
import PDFKit
import UIKit
import UniformTypeIdentifiers

/// Reads the PDFs that the user chooses, where they are. Failures go to the app only as codes: the
/// texts of the system may have the name of the file in them.
class Pdf: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
  private class File {
    let url: URL
    let hasAccess: Bool
    /// Only for the main thread.
    var opening: (coordinator: NSFileCoordinator, result: FlutterResult)?
    // Only for the queue.
    var document: PDFDocument?
    private var drawn = 0

    init(_ url: URL) {
      self.url = url
      hasAccess = url.startAccessingSecurityScopedResource()
    }

    func page(_ number: Int) throws -> PDFPage {
      // PDFKit keeps the pictures of every page it has drawn until the document is gone.
      if drawn == Pdf.pagesPerDocument, let url = document?.documentURL {
        document = nil
        document = PDFDocument(url: url)
        drawn = 0
      }
      guard let page = document?.page(at: number) else { throw Problem.cannotOpen }
      drawn += 1
      return page
    }
  }

  private enum Problem: String, Error {
    case password, cannotOpen, cannotLoad, noSpace

    /// `fallback`, unless the phone has no space.
    init(_ error: Error, else fallback: Problem) {
      let error = error as NSError
      if (error.domain == NSCocoaErrorDomain && error.code == NSFileWriteOutOfSpaceError)
        || (error.domain == NSPOSIXErrorDomain && error.code == Int(ENOSPC))
      {
        self = .noSpace
      } else if let cause = error.userInfo[NSUnderlyingErrorKey] as? Error {
        self.init(cause, else: fallback)
      } else {
        self = fallback
      }
    }
  }

  private static let pagesPerDocument = 50

  /// All the work with open files. Loading is not here: a cloud that hangs would stop everything.
  private let queue = DispatchQueue(label: "openpagelex.pdf", qos: .userInitiated)
  private var picking: FlutterResult?
  private var files: [Int: File] = [:]
  private var lastId = 0

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "openpagelex/pdf", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in self.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    if call.method == "pick" { return pick(result) }
    guard let arguments = call.arguments as? [String: Any], let id = arguments["id"] as? Int else {
      return result(FlutterMethodNotImplemented)
    }
    guard let file = files[id] else { return Pdf.fail(.cannotOpen, result) }
    switch call.method {
    case "open":
      open(id, file, result)
    case "close":
      close(id, file)
      result(nil)
    case "thumbnail":
      guard let page = arguments["page"] as? Int, let width = arguments["width"] as? Int,
        let height = arguments["height"] as? Int
      else { return result(FlutterMethodNotImplemented) }
      run(result) {
        FlutterStandardTypedData(
          bytes: try Pdf.jpeg(file, page, CGSize(width: width, height: height), quality: 0.8))
      }
    case "save":
      guard let page = arguments["page"] as? Int, let side = arguments["side"] as? Int,
        let path = arguments["path"] as? String
      else { return result(FlutterMethodNotImplemented) }
      run(result) {
        let jpeg = try Pdf.jpeg(file, page, CGSize(width: side, height: side), quality: 0.95)
        do {
          try jpeg.write(to: URL(fileURLWithPath: path))
        } catch {
          throw Problem(error, else: .cannotOpen)
        }
        return nil
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Choosing

  private func pick(_ result: @escaping FlutterResult) {
    let window = UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }.first
    guard picking == nil, var top = window?.rootViewController else { return result(nil) }
    while let next = top.presentedViewController { top = next }
    picking = result
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf])
    picker.delegate = self
    // For a swipe down, which is not always reported as a cancellation.
    picker.presentationController?.delegate = self
    top.present(picker, animated: true)
  }

  func documentPicker(_: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = picking, let url = urls.first else { return endPicking() }
    picking = nil
    let file = File(url)
    lastId += 1
    files[lastId] = file
    let status = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
      .ubiquitousItemDownloadingStatus
    result([
      "id": lastId, "name": url.lastPathComponent, "isInCloud": status == .notDownloaded,
    ])
  }

  func documentPickerWasCancelled(_: UIDocumentPickerViewController) { endPicking() }

  func presentationControllerDidDismiss(_: UIPresentationController) { endPicking() }

  private func endPicking() {
    picking?(nil)
    picking = nil
  }

  // MARK: Opening and closing

  private func open(_ id: Int, _ file: File, _ result: @escaping FlutterResult) {
    guard file.opening == nil else { return Pdf.fail(.cannotOpen, result) }
    let coordinator = NSFileCoordinator()
    file.opening = (coordinator, result)
    DispatchQueue.global(qos: .userInitiated).async {
      var error: NSError?
      var loaded: URL?
      // Loads the file from the cloud first.
      coordinator.coordinate(readingItemAt: file.url, error: &error) { loaded = $0 }
      DispatchQueue.main.async {
        // Closed meanwhile.
        guard self.files[id] != nil else { return }
        let end = { (answer: Any?) in
          guard let result = file.opening?.result else { return }
          file.opening = nil
          result(answer)
        }
        guard let loaded else {
          return Pdf.fail(error.map { Problem($0, else: .cannotLoad) } ?? .cannotLoad, end)
        }
        self.run(end) {
          guard let document = PDFDocument(url: loaded) else { throw Problem.cannotOpen }
          if document.isLocked { throw Problem.password }
          if document.pageCount == 0 { throw Problem.cannotOpen }
          file.document = document
          return document.pageCount
        }
      }
    }
  }

  private func close(_ id: Int, _ file: File) {
    files[id] = nil
    file.opening?.coordinator.cancel()
    file.opening?.result(nil)
    file.opening = nil
    queue.async {
      file.document = nil
      if file.hasAccess { file.url.stopAccessingSecurityScopedResource() }
    }
  }

  // MARK: Pages

  /// The page as it is turned in the file, on white, as large as fits into `limit`.
  private static func jpeg(_ file: File, _ number: Int, _ limit: CGSize, quality: CGFloat) throws -> Data {
    let page = try file.page(number)
    let box = page.bounds(for: .cropBox).size
    let isTurned = page.rotation % 180 != 0
    let full = isTurned ? CGSize(width: box.height, height: box.width) : box
    guard full.width > 0, full.height > 0 else { throw Problem.cannotOpen }
    let scale = min(limit.width / full.width, limit.height / full.height)
    let size = CGSize(
      width: max(1, (full.width * scale).rounded()), height: max(1, (full.height * scale).rounded()))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      context.cgContext.translateBy(x: 0, y: size.height)
      context.cgContext.scaleBy(x: scale, y: -scale)
      page.draw(with: .cropBox, to: context.cgContext)
    }
    guard let data = image.jpegData(compressionQuality: quality) else { throw Problem.cannotOpen }
    return data
  }

  /// Does the work in the queue and answers on the main thread.
  private func run(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?) {
    queue.async {
      let answer = autoreleasepool { Result { try work() } }
      DispatchQueue.main.async {
        switch answer {
        case .success(let value): result(value)
        case .failure(let error): Pdf.fail(error as? Problem ?? .cannotOpen, result)
        }
      }
    }
  }

  private static func fail(_ problem: Problem, _ result: FlutterResult) {
    result(FlutterError(code: problem.rawValue, message: nil, details: nil))
  }
}
