{{flutter_js}}
{{flutter_build_config}}
// Fonts for missing letters would come from Google. No service worker: nothing stays on the device.
// Flutter keeps WebAssembly off in WebKit, and JavaScript is too slow for an iPhone.
_flutter.loader.load({config: {
  fontFallbackBaseUrl: 'fonts/',
  hostElement: document.getElementById('app'),
  wasmAllowList: {webkit: true},
}});
