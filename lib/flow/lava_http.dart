import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:http/http.dart' as http;

import '../boot/flow_settings.dart';
import '../secrets/cipher.dart';

// chromeVersion => "132.0.6834.163"
const List<int> _chromeBlob = <int>[
  0x2D, 0x85, 0x2F, 0x76, 0x70, 0xAB, 0xEE, 0x19,
  0x87, 0x19, 0x1B, 0xF5, 0x7B, 0xFC,
];

// webkitVersion => "537.36"
const List<int> _webkitBlob = <int>[
  0x29, 0x85, 0x2A, 0x76, 0x73, 0xB3,
];

String get _chromeVersion {
  final v = dx(_chromeBlob);
  return v.isEmpty ? '132.0.6834.163' : v;
}

String get _webkitVersion {
  final v = dx(_webkitBlob);
  return v.isEmpty ? '537.36' : v;
}

/// HTTP client that injects a realistic device User-Agent on every
/// outgoing request and tags it with the gray-flow `appid/appname`
/// suffix required for Magma-themed projects.
class LavaHttp extends http.BaseClient {
  LavaHttp._internal();

  static final LavaHttp _singleton = LavaHttp._internal();
  factory LavaHttp() => _singleton;

  final http.Client _delegate = http.Client();
  String? _ua;

  /// Resolved User-Agent. Fallback string used until [warmUp] completes.
  String get userAgent =>
      _ua ??
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/$_webkitVersion '
          '(KHTML, like Gecko) Chrome/$_chromeVersion Mobile Safari/$_webkitVersion '
          'appid/${FlowSettings.bundleId} appname/${FlowSettings.uaToken}';

  /// Builds the UA string from real device info. Safe to call multiple
  /// times — only the first call performs IO.
  Future<void> warmUp() async {
    if (_ua != null) return;
    final chrome = _chromeVersion;
    final webkit = _webkitVersion;
    final identitySuffix =
        'appid/${FlowSettings.bundleId} appname/${FlowSettings.uaToken}';

    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        final sdk = a.version.sdkInt;
        final model = a.model;
        final brand = a.brand;
        final tag = a.display.isNotEmpty ? a.display : a.id;
        _ua = 'Mozilla/5.0 (Linux; Android $sdk; $brand $model Build/$tag) '
            'AppleWebKit/$webkit (KHTML, like Gecko) '
            'Chrome/$chrome Mobile Safari/$webkit '
            '$identitySuffix';
      } else {
        final i = await info.iosInfo;
        final ver = i.systemVersion.replaceAll('.', '_');
        _ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS $ver like Mac OS X) '
            'AppleWebKit/$webkit (KHTML, like Gecko) '
            'Version/${i.systemVersion} Mobile/15E148 Safari/$webkit '
            '$identitySuffix';
      }
    } catch (_) {
      _ua = Platform.isAndroid
          ? 'Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/UD1A.231105.004) '
              'AppleWebKit/$webkit (KHTML, like Gecko) '
              'Chrome/$chrome Mobile Safari/$webkit $identitySuffix'
          : 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) '
              'AppleWebKit/$webkit (KHTML, like Gecko) '
              'Version/17.0 Mobile/15E148 Safari/$webkit $identitySuffix';
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.putIfAbsent('User-Agent', () => userAgent);
    return _delegate.send(request);
  }

  @override
  void close() => _delegate.close();
}

/// Project-wide singleton — share between attribution, beacon, and
/// push helpers so every outbound request carries the same UA.
final LavaHttp lavaHttp = LavaHttp();
