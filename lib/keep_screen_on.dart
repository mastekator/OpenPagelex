import 'package:flutter/services.dart';

const _channel = MethodChannel('openpagelex/screen');

int _users = 0;

/// Until everyone who has called it with true calls it with false, the phone does not turn its
/// screen off by itself.
void keepScreenOn(bool value) {
  final wasOn = _users > 0;
  _users += value ? 1 : -1;
  if (_users > 0 != wasOn) {
    _channel.invokeMethod<void>('keepOn', value).ignore();
  }
}
