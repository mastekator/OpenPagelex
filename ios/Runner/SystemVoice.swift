import AVFoundation
import Flutter

/// Reads words aloud with the voices of the iPhone and plays recorded ones. Every phrase has a
/// number, and the app gets "started" and "finished" with it, and "line" for each line of a text.
///
/// Also plays the short sounds of answers. They give way to words, and nobody waits for their end.
class SystemVoice: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
  private let channel: FlutterMethodChannel
  private let synthesizer = AVSpeechSynthesizer()
  /// The sources are an AVSpeechUtterance for each line or one AVAudioPlayer, empty if there is
  /// nothing to play.
  private var current: (id: Int, sources: [AnyObject])?

  /// Whether the app wants sounds of answers.
  private var hasSounds = false
  /// The players of these sounds are used only here: the main thread draws the animations, and
  /// loading would stop them.
  private let soundQueue = DispatchQueue(label: "openpagelex.sounds", qos: .userInitiated)
  private var sounds: [String: AVAudioPlayer] = [:]
  private var ringing: AVAudioPlayer?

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
        let lines = phrase["lines"] as? [String], let voice = phrase["voice"] as? String,
        let isQuiet = phrase["isQuiet"] as? Bool
      else { return result(FlutterMethodNotImplemented) }
      result(nil)
      speak(id, lines, voice, isQuiet)
    case "play":
      guard let phrase = call.arguments as? [String: Any], let id = phrase["id"] as? Int,
        let isQuiet = phrase["isQuiet"] as? Bool
      else { return result(FlutterMethodNotImplemented) }
      let player: AVAudioPlayer?
      if let path = phrase["path"] as? String {
        player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      } else if let recording = phrase["data"] as? FlutterStandardTypedData {
        // There was no space for a file.
        player = try? AVAudioPlayer(data: recording.data)
      } else {
        return result(FlutterMethodNotImplemented)
      }
      result(nil)
      play(id, player, isQuiet)
    case "prepareSounds":
      guard let assets = call.arguments as? [String] else { return result(FlutterMethodNotImplemented) }
      prepareSounds(assets, result)
    case "playSound":
      guard let asset = call.arguments as? String else { return result(FlutterMethodNotImplemented) }
      result(nil)
      // The word is more important, and later the sound would be out of place.
      if current == nil { soundQueue.async { self.playSound(asset) } }
    case "hushSound":
      result(nil)
      soundQueue.async { self.hush(0.08) }
    case "stop":
      result(nil)
      end("interrupted")
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func speak(_ id: Int, _ lines: [String], _ voice: String, _ isQuiet: Bool) {
    let voice = AVSpeechSynthesisVoice(identifier: voice)
    let lines = lines.map { AVSpeechUtterance(string: $0) }
    guard begin(id, lines, isQuiet) else { return }
    // Without this check the default voice would read the word.
    guard voice != nil, !lines.isEmpty else { return end("failed") }
    for (i, line) in lines.enumerated() {
      line.voice = voice
      // Lines of different people would sound as one.
      if i > 0 { line.preUtteranceDelay = 0.5 }
      synthesizer.speak(line)
    }
  }

  private func play(_ id: Int, _ player: AVAudioPlayer?, _ isQuiet: Bool) {
    guard begin(id, player.map { [$0] } ?? [], isQuiet) else { return }
    guard let player else { return end("damaged") }
    player.delegate = self
    guard player.play() else { return end("failed") }
    channel.invokeMethod("started", arguments: [id])
  }

  /// Loads the sounds, in place of the previous ones, and answers when they are ready.
  private func prepareSounds(_ assets: [String], _ result: @escaping FlutterResult) {
    hasSounds = !assets.isEmpty
    // Before the first player: with the default category it would stop the music of other apps.
    // A word keeps its own category, and its end sets this one.
    if hasSounds && current == nil { useSoundCategory() }
    soundQueue.async {
      self.hush(0.04)
      self.sounds = [:]
      for asset in assets {
        let key = FlutterDartProject.lookupKey(forAsset: asset)
        guard let url = Bundle.main.url(forResource: key, withExtension: nil),
          let player = try? AVAudioPlayer(contentsOf: url)
        else { continue }
        player.prepareToPlay()
        self.sounds[asset] = player
      }
      DispatchQueue.main.async { result(nil) }
    }
  }

  /// Not heard with the ringer switched off; the music of other apps plays on as loud as before.
  private func useSoundCategory() {
    try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
  }

  private func playSound(_ asset: String) {
    guard let player = sounds[asset] else { return }
    hush(0.04)
    player.setVolume(1, fadeDuration: 0)
    player.currentTime = 0
    player.play()
    ringing = player
  }

  /// Fades out the sound that is heard now.
  private func hush(_ seconds: TimeInterval) {
    guard let player = ringing else { return }
    ringing = nil
    player.setVolume(0, fadeDuration: seconds)
    soundQueue.asyncAfter(deadline: .now() + seconds) {
      // The same sound may have begun again.
      if self.ringing !== player { player.stop() }
    }
  }

  /// Interrupts the previous phrase and takes the sound. One that [isQuiet] is not heard with the
  /// ringer switched off, any other is. The music of other apps gets quieter meanwhile.
  private func begin(_ id: Int, _ sources: [AnyObject], _ isQuiet: Bool) -> Bool {
    silence()
    soundQueue.async { self.hush(0.08) }
    current = (id, sources)
    let session = AVAudioSession.sharedInstance()
    do {
      if !isQuiet {
        try session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
      } else if (try? session.setCategory(.ambient, mode: .default, options: .duckOthers)) == nil {
        // Apple names this option only for other categories: without it the music stays as loud.
        try session.setCategory(.ambient, mode: .default)
      }
      try session.setActive(true)
      return true
    } catch {
      end("failed")
      return false
    }
  }

  private func silence() {
    (current?.sources.first as? AVAudioPlayer)?.stop()
    current = nil
    synthesizer.stopSpeaking(at: .immediate)
  }

  private func end(_ result: String) {
    guard let id = current?.id else { return }
    silence()
    // Gives the music its volume back.
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    if hasSounds {
      useSoundCategory()
      // Giving the sound away has undone this, and the next answer must not wait for it.
      soundQueue.async { self.sounds.values.forEach { $0.prepareToPlay() } }
    }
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
      guard let line = self.current?.sources.firstIndex(where: { $0 === utterance }) else { return }
      if line == 0 { self.channel.invokeMethod("started", arguments: [self.current!.id]) }
      // The system tells about the start before the pause.
      DispatchQueue.main.asyncAfter(deadline: .now() + utterance.preUtteranceDelay) {
        guard let current = self.current, current.sources.contains(where: { $0 === utterance }) else { return }
        self.channel.invokeMethod("line", arguments: [current.id, line])
      }
    }
  }

  func speechSynthesizer(_: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    DispatchQueue.main.async {
      // The last line. An earlier one is followed by the next.
      if self.current?.sources.last === utterance { self.end("spoken") }
    }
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
      if self.current?.sources.contains(where: { $0 === source }) == true { self.end(result) }
    }
  }
}
