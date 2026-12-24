import AVFoundation
import Flutter

/// Reads words aloud with the voices of the iPhone and plays recorded ones. Every phrase has a
/// number, and the app gets "started" and "finished" with it.
class SystemVoice: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
  private let channel: FlutterMethodChannel
  private let synthesizer = AVSpeechSynthesizer()
  /// The source is an AVSpeechUtterance or an AVAudioPlayer, nil if there is nothing to play.
  private var current: (id: Int, source: AnyObject?)?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "openpagelex/speech", binaryMessenger: messenger)
    super.init()
    synthesizer.delegate = self
    // The channel keeps this object alive.
    channel.setMethodCallHandler { call, result in self.handle(call, result) }
    NotificationCenter.default.addObserver(
      self, selector: #selector(onInterruption), name: AVAudioSession.interruptionNotification, object: nil)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "voices":
      guard let language = call.arguments as? String else { return result(FlutterMethodNotImplemented) }
      // The first request for the list is slow.
      DispatchQueue.global(qos: .userInitiated).async {
        let voices = AVSpeechSynthesisVoice.speechVoices().map {
          // iPhone lists only downloaded voices, and they work without a network.
          ["id": $0.identifier, "language": $0.language, "quality": $0.quality.rawValue, "offline": true]
            as [String: Any]
        }
        let preferred = AVSpeechSynthesisVoice(language: language)?.identifier
        DispatchQueue.main.async { result(["voices": voices, "preferred": preferred as Any]) }
      }
    case "speak":
      guard let phrase = call.arguments as? [String: Any], let id = phrase["id"] as? Int,
        let text = phrase["text"] as? String, let voice = phrase["voice"] as? String
      else { return result(FlutterMethodNotImplemented) }
      result(nil)
      speak(id, text, voice)
    case "play":
      guard let phrase = call.arguments as? [String: Any], let id = phrase["id"] as? Int,
        let path = phrase["path"] as? String
      else { return result(FlutterMethodNotImplemented) }
      result(nil)
      play(id, path)
    case "stop":
      result(nil)
      end("interrupted")
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func speak(_ id: Int, _ text: String, _ voice: String) {
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = AVSpeechSynthesisVoice(identifier: voice)
    guard begin(id, utterance) else { return }
    // Without this check the default voice would read the word.
    guard utterance.voice != nil else { return end("failed") }
    synthesizer.speak(utterance)
  }

  private func play(_ id: Int, _ path: String) {
    let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
    guard begin(id, player) else { return }
    guard let player else { return end("damaged") }
    player.delegate = self
    guard player.play() else { return end("failed") }
    channel.invokeMethod("started", arguments: [id])
  }

  /// Interrupts the previous phrase and takes the sound.
  private func begin(_ id: Int, _ source: AnyObject?) -> Bool {
    silence()
    current = (id, source)
    let session = AVAudioSession.sharedInstance()
    do {
      // Heard with the ringer switched off; the music of other apps gets quieter meanwhile.
      try session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
      try session.setActive(true)
      return true
    } catch {
      end("failed")
      return false
    }
  }

  private func silence() {
    (current?.source as? AVAudioPlayer)?.stop()
    current = nil
    synthesizer.stopSpeaking(at: .immediate)
  }

  private func end(_ result: String) {
    guard let id = current?.id else { return }
    silence()
    // Gives the music its volume back.
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    channel.invokeMethod("finished", arguments: [id, result])
  }

  /// A phone call, an alarm or another app takes the sound.
  @objc private func onInterruption(_ notification: Notification) {
    let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
    guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
    DispatchQueue.main.async { self.end("interrupted") }
  }

  func speechSynthesizer(_: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
    DispatchQueue.main.async {
      guard let current = self.current, current.source === utterance else { return }
      self.channel.invokeMethod("started", arguments: [current.id])
    }
  }

  func speechSynthesizer(_: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    onEnd(utterance, "spoken")
  }

  func speechSynthesizer(_: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    onEnd(utterance, "interrupted")
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully isWhole: Bool) {
    onEnd(player, isWhole ? "spoken" : "damaged")
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    onEnd(player, "damaged")
  }

  private func onEnd(_ source: AnyObject, _ result: String) {
    DispatchQueue.main.async {
      if self.current?.source === source { self.end(result) }
    }
  }
}
