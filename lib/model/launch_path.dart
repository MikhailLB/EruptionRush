/// Persisted decision for which experience the user sees on every
/// subsequent launch. Set once on the first launch by the boot
/// orchestrator (`IgnitionGate`) based on the beacon response.
enum LaunchPath {
  /// Backend approved the gray (portal) experience and we have a URL
  /// to load in the WebView shell.
  gray,

  /// Backend declined or attribution looked organic; we route to the
  /// native game forever.
  white,

  /// First launch — no decision has been recorded yet.
  undecided;

  static LaunchPath restore(String? marker) {
    switch (marker) {
      case 'gray':
        return LaunchPath.gray;
      case 'white':
        return LaunchPath.white;
      default:
        return LaunchPath.undecided;
    }
  }

  String persist() {
    switch (this) {
      case LaunchPath.gray:
        return 'gray';
      case LaunchPath.white:
        return 'white';
      case LaunchPath.undecided:
        return 'undecided';
    }
  }
}
