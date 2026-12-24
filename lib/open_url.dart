import 'package:flutter/services.dart';

const _channel = MethodChannel('openpagelex/open_url');

/// Opens [url] in the browser. False if the phone could not do it. Pass only addresses that
/// are written in the app.
Future<bool> openUrl(String url) async {
  try {
    return await _channel.invokeMethod<bool>('open', url) ?? false;
  } on Exception {
    return false;
  }
}
