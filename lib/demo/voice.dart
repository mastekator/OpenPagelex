import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:http/http.dart' as http;

/// Answers instead of the native code of the voice, see `SystemVoice`: it has one voice, which
/// plays ready recordings by the text of a line. The sounds of the answers are played here too.
class DemoVoice {
  /// [_files] are the addresses of the recordings by their texts.
  DemoVoice(this._files) {
    _channel.setMethodCallHandler(_answer);
    // A browser gives no sound before the first touch, and may take it away in the background.
    final resume = (() => _context.resume()).toJS;
    for (final event in ['pointerup', 'click', 'keydown']) {
      _listen(event, resume, true);
    }
  }

  final Map<String, String> _files;
  final _channel = MethodChannel(
    'openpagelex/speech',
    const StandardMethodCodec(),
    webPluginRegistrar,
  );
  final _context = _AudioContext();
  final _loaded = <String, Future<_Buffer>>{};

  /// The phrase that is read now, and its lines.
  int? _phrase;
  var _lines = <_Source>[];
  _Source? _sound;

  Future<Object?> _answer(MethodCall call) async {
    switch (call.method) {
      case 'voices':
        return {
          'voices': [
            {
              'id': 'demo',
              'language': call.arguments,
              'quality': 1,
              'offline': true,
            },
          ],
        };
      case 'speak':
        final phrase = call.arguments as Map<Object?, Object?>;
        await _speak(
          phrase['id']! as int,
          (phrase['lines']! as List<Object?>).cast(),
        );
      case 'stop':
        _end('interrupted');
      case 'prepareSounds':
        await [
          for (final asset in call.arguments as List<Object?>)
            _load('assets/$asset'),
        ].wait;
      case 'playSound':
        final sound = await _load('assets/${call.arguments}');
        // Never late, and a word is more important.
        if (_context.state == 'running' && _phrase == null) {
          _sound = _play(sound, 0);
        }
      case 'hushSound':
        _sound?.stop();
    }
    return null;
  }

  Future<void> _speak(int id, List<String> lines) async {
    _end('interrupted');
    _phrase = id;
    final List<_Buffer> buffers;
    try {
      buffers = await [for (final line in lines) _load(_files[line]!)].wait;
      await _context.resume().toDart;
    } catch (_) {
      if (_phrase == id) _end('failed');
      return;
    }
    if (_phrase != id) return;
    _tell('started', [id]);
    var wait = 0.0;
    for (final (i, buffer) in buffers.indexed) {
      _lines.add(_play(buffer, _context.currentTime + wait));
      Timer(Duration(milliseconds: (wait * 1000).round()), () {
        if (_phrase == id) _tell('line', [id, i]);
      });
      wait += buffer.duration;
    }
    _lines.last.onended = (() {
      if (_phrase == id) _end('spoken');
    }).toJS;
  }

  void _end(String result) {
    final id = _phrase;
    if (id == null) return;
    _phrase = null;
    for (final line in _lines) {
      line.stop();
    }
    _lines = [];
    _tell('finished', [id, result]);
  }

  void _tell(String event, List<Object> arguments) =>
      unawaited(_channel.invokeMethod<void>(event, arguments));

  Future<_Buffer> _load(String url) => _loaded[url] ??= () async {
    try {
      final bytes = await http.readBytes(Uri.parse(url));
      return await _context.decodeAudioData(bytes.buffer.toJS).toDart;
    } catch (_) {
      // The next try asks for it again.
      unawaited(_loaded.remove(url));
      rethrow;
    }
  }();

  _Source _play(_Buffer buffer, double at) => _context.createBufferSource()
    ..buffer = buffer
    ..connect(_context.destination)
    ..start(at);
}

@JS('addEventListener')
external void _listen(String event, JSFunction listener, bool isCapture);

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external _AudioContext();
  external JSObject get destination;
  external String get state;
  external double get currentTime;
  external JSPromise<JSAny?> resume();
  external JSPromise<_Buffer> decodeAudioData(JSArrayBuffer data);
  external _Source createBufferSource();
}

extension type _Buffer(JSObject _) implements JSObject {
  external double get duration;
}

extension type _Source(JSObject _) implements JSObject {
  external set buffer(_Buffer buffer);
  external void connect(JSObject to);
  external void start(double at);
  external void stop();
  external set onended(JSFunction listener);
}
