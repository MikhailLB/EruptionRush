// Run with:  dart run tool/seal_keys.dart
// Prints byte-array literals to paste into:
//   lib/boot/beacon_endpoint.dart
//   lib/boot/attribution_keys.dart
//   lib/flow/lava_http.dart

import '../lib/secrets/cipher.dart';

void main() {
  const items = <String, String>{
    'beaconUrl': 'https://eruptionrush.com/config.php',
    'devKey': 'LfQ4xSoWHhd3JCofvExfGB',
    'firebaseSender': '669572781113',
    'gcdHost': 'https://gcdsdk.appsflyer.com',
    'gcdPath': '/install_data/v4.0/',
    'chromeVersion': '132.0.6834.163',
    'webkitVersion': '537.36',
  };

  items.forEach((name, plain) {
    final bytes = ex(plain);
    final formatted = bytes
        .map((b) => '0x${b.toRadixString(16).padLeft(2, '0').toUpperCase()}')
        .toList();

    final buf = StringBuffer()
      ..writeln('// $name => "$plain"')
      ..write('const _$name = <int>[');
    for (var i = 0; i < formatted.length; i++) {
      if (i % 8 == 0) buf.write('\n  ');
      buf.write(formatted[i]);
      if (i != formatted.length - 1) buf.write(', ');
    }
    buf.writeln('\n];\n');
    print(buf.toString());
  });
}
