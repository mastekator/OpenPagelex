import 'package:flutter/services.dart';

const _channel = MethodChannel('openpagelex/screen');

/// Until it is called with false, the phone does not turn its screen off by itself.
void keepScreenOn(bool value) =>
    _channel.invokeMethod<void>('keepOn', value).ignore();
