import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/launch_path.dart';

/// Persistent storage adapter for the gray flow.
///
/// Secrets (live URL, push URL) sit in [FlutterSecureStorage]; soft
/// state (mode marker, push opt-in flags, skip-until timestamp) lives
/// in [SharedPreferences].
class LocalVault {
  // SharedPreferences keys
  static const String _kPath = 'er_launch_path';
  static const String _kExpiry = 'er_portal_expiry';
  static const String _kPromoSkipUntil = 'er_promo_skip_until';
  static const String _kPromoGranted = 'er_promo_granted';
  static const String _kPromoOsDenied = 'er_promo_os_denied';

  // Secure-storage keys
  static const String _kPortalUrl = 'er_portal_u';
  static const String _kPushUrl = 'er_push_u';

  late final SharedPreferences _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<void> warmUp() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // --------------- Launch path ---------------
  LaunchPath readLaunchPath() => LaunchPath.restore(_prefs.getString(_kPath));

  Future<void> storeLaunchPath(LaunchPath p) =>
      _prefs.setString(_kPath, p.persist());

  // --------------- Portal URL ---------------
  Future<String?> readPortalUrl() => _secure.read(key: _kPortalUrl);

  Future<void> storePortalUrl(String url) =>
      _secure.write(key: _kPortalUrl, value: url);

  int? readPortalExpiry() => _prefs.getInt(_kExpiry);

  Future<void> storePortalExpiry(int ts) => _prefs.setInt(_kExpiry, ts);

  bool isPortalUrlExpired() {
    final ts = readPortalExpiry();
    if (ts == null) return true;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec >= ts;
  }

  // --------------- Push notification opt-in ---------------
  bool isPromoGranted() => _prefs.getBool(_kPromoGranted) ?? false;

  Future<void> markPromoGranted(bool v) => _prefs.setBool(_kPromoGranted, v);

  bool isPromoOsDenied() => _prefs.getBool(_kPromoOsDenied) ?? false;

  /// Set once when the OS reports the user permanently denied the
  /// notification permission. Without this flag, the promo screen
  /// would reappear after the 3-day skip window but the system
  /// dialog would no longer pop, leaving users stuck on a useless
  /// screen.
  Future<void> markPromoOsDenied() => _prefs.setBool(_kPromoOsDenied, true);

  int? readPromoSkipUntil() => _prefs.getInt(_kPromoSkipUntil);

  Future<void> storePromoSkipUntil(int ts) =>
      _prefs.setInt(_kPromoSkipUntil, ts);

  bool shouldOfferPromo() {
    if (isPromoGranted()) return false;
    if (isPromoOsDenied()) return false;
    final until = readPromoSkipUntil();
    if (until == null) return true;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec >= until;
  }

  // --------------- One-shot push URL ---------------
  Future<String?> readPushUrl() => _secure.read(key: _kPushUrl);

  Future<void> storePushUrl(String? url) async {
    if (url == null || url.isEmpty) {
      await _secure.delete(key: _kPushUrl);
    } else {
      await _secure.write(key: _kPushUrl, value: url);
    }
  }

  Future<String?> takePushUrl() async {
    final url = await readPushUrl();
    if (url != null) await _secure.delete(key: _kPushUrl);
    return url;
  }
}
