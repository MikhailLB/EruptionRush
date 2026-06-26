import 'dart:convert';
import 'dart:typed_data';

// ============================================================
// Cipher — string obfuscator for sensitive gray-flow strings.
//
// Approach is intentionally different from any other project in
// the fleet so the compiled binary does not share recognisable
// byte patterns with sibling apps.
//
//   * 32-byte rolling key (other projects in the fleet use 16)
//   * FNV-1a 32-bit hash of the seed phrase
//   * Xorshift32 expanding the hash into the key stream
//   * Each output byte is XOR'd against the key AND a per-index
//     rotational mask `(i * 7) & 0xFF`, so identical input bytes
//     never produce the same cipher byte twice in a row.
//
// To regenerate the embedded byte arrays after changing the
// seed below, run:   dart run tool/seal_keys.dart
// ============================================================

const List<int> _seedBytes = <int>[
  // ASCII for "lavaRushBootV3" — change this AND re-run seal_keys.dart
  // whenever this codec is reused in a different application.
  0x6C, 0x61, 0x76, 0x61, 0x52, 0x75, 0x73, 0x68,
  0x42, 0x6F, 0x6F, 0x74, 0x56, 0x33,
];

const int _keyBytes = 32;

Uint8List _buildStream() {
  if (_seedBytes.isEmpty) return Uint8List(_keyBytes);

  // FNV-1a 32-bit hash of the seed.
  var h = 0x811C9DC5;
  for (final b in _seedBytes) {
    h = (h ^ b) & 0xFFFFFFFF;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }

  // Xorshift32 fan-out into the key buffer.
  var state = h == 0 ? 0xC3D2E1F0 : h;
  final stream = Uint8List(_keyBytes);
  for (var i = 0; i < stream.length; i++) {
    state = (state ^ ((state << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    state = (state ^ (state >>> 17)) & 0xFFFFFFFF;
    state = (state ^ ((state << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    stream[i] = state & 0xFF;
  }
  return stream;
}

final Uint8List _stream = _buildStream();

/// Decode a cipher byte list back to its UTF-8 string.
String dx(List<int> bytes) {
  if (bytes.isEmpty) return '';
  final out = Uint8List(bytes.length);
  for (var i = 0; i < bytes.length; i++) {
    out[i] = (bytes[i] ^ _stream[i % _stream.length] ^ ((i * 7) & 0xFF)) & 0xFF;
  }
  return utf8.decode(out);
}

/// Encode a plaintext string into a cipher byte list. Used by the
/// tool/seal_keys.dart helper at build prep time only — never call
/// this from production code paths.
List<int> ex(String plain) {
  final raw = utf8.encode(plain);
  final out = Uint8List(raw.length);
  for (var i = 0; i < raw.length; i++) {
    out[i] = (raw[i] ^ _stream[i % _stream.length] ^ ((i * 7) & 0xFF)) & 0xFF;
  }
  return out;
}
