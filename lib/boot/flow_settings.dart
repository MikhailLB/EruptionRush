import 'attribution_keys.dart';
import 'beacon_endpoint.dart';
import 'legal_links.dart';

/// Central façade for app-level constants used by the gray flow.
/// All sensitive strings are resolved lazily from cipher byte arrays
/// in the sibling files so they never appear as plain literals.
class FlowSettings {
  FlowSettings._();

  /// Android application id. Must match `applicationId` in
  /// `android/app/build.gradle.kts`.
  static const String bundleId = 'com.warsrupt.eruptioncrush';

  /// Play Store package name (same as bundleId on Android).
  static const String storeId = 'com.warsrupt.eruptioncrush';

  /// Human-friendly app name — broadcast in the gray-flow User-Agent
  /// suffix (`appname/EruptionRush`) and used for log tags.
  static const String displayName = 'Eruption Rush';

  /// Single token form of the app name (no spaces, PascalCase) — used
  /// in the `appname/...` UA suffix for Magma/volcanic themed games.
  static const String uaToken = 'EruptionRush';

  /// iOS only — App Store numeric ID. Left blank on Android-only builds.
  static const String iosStoreId = '';

  /// POST endpoint that returns `{ok, url, expires}`.
  static String get beaconUrl => resolveBeaconUrl();

  /// AppsFlyer Dev Key.
  static String get devKey => resolveDevKey();

  /// Firebase sender ID (project number).
  static String get firebaseSenderId => resolveFirebaseSenderId();

  /// Privacy policy URL (rendered both inside the game menu and the
  /// gray-flow info viewer).
  static String get privacyUrl => kPrivacyPolicyUrl;

  /// Support URL.
  static String get supportUrl => kSupportUrl;

  /// Seconds to wait before re-showing the push permission promo
  /// after the user taps "Skip" (TZ: 3 days).
  static const int promoRetryWindowSec = 3 * 24 * 60 * 60;

  /// Delay before retrying attribution through GCD when the first
  /// callback reports `af_status == "Organic"` (TZ: 5 seconds).
  static const int organicRecheckSec = 5;

  /// Hard timeout for the beacon POST.
  static const int beaconTimeoutSec = 15;

  /// Attribution wait timeout on the very first launch.
  static const int firstLaunchAttributionTimeoutSec = 30;

  /// Attribution wait timeout for warm starts (online mode).
  static const int warmStartAttributionTimeoutSec = 10;

  /// Deep link callback timeout.
  static const int deepLinkTimeoutSec = 5;
}
