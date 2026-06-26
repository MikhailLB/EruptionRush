import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Network reachability helper.
///
/// Treats VPN, Bluetooth tethering and "other" transports as valid
/// network interfaces — the default `connectivity_plus` payload
/// briefly reports `ConnectivityResult.none` when a VPN is being
/// brought up, which would otherwise produce a phantom no-internet
/// screen on a healthy connection.
///
/// DNS probe timeout is intentionally raised to 7 s. Real failures
/// throw `SocketException` immediately (no route), so the larger
/// timeout only costs latency in the slow-network case.
class NetPulse {
  NetPulse({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  static const Set<ConnectivityResult> _liveTransports = {
    ConnectivityResult.wifi,
    ConnectivityResult.mobile,
    ConnectivityResult.ethernet,
    ConnectivityResult.vpn,
    ConnectivityResult.bluetooth,
    ConnectivityResult.other,
  };

  static const List<String> _probeHosts = ['cloudflare.com', 'apple.com'];

  Future<bool> isReachable() async {
    final List<ConnectivityResult> results =
        await _connectivity.checkConnectivity();
    if (!results.any(_liveTransports.contains)) return false;

    for (final host in _probeHosts) {
      try {
        final answer = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 7));
        if (answer.isNotEmpty && answer.first.rawAddress.isNotEmpty) {
          return true;
        }
      } on SocketException {
        continue;
      } catch (_) {
        continue;
      }
    }
    return false;
  }

  Stream<List<ConnectivityResult>> get stream =>
      _connectivity.onConnectivityChanged;
}
