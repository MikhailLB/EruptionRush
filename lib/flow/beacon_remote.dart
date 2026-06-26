import 'dart:async';
import 'dart:convert';

import '../boot/flow_settings.dart';
import '../model/beacon_reply.dart';
import 'lava_http.dart';
import 'local_vault.dart';

/// Talks to the gray-flow backend endpoint that decides whether the
/// current user gets the portal WebView or the native game.
class BeaconRemote {
  BeaconRemote(this._vault);

  final LocalVault _vault;

  Future<BeaconReply> dispatch(Map<String, dynamic> body) async {
    final endpoint = FlowSettings.beaconUrl;
    if (endpoint.isEmpty) {
      return BeaconReply.failure('beacon-not-configured');
    }

    try {
      final response = await lavaHttp
          .post(
            Uri.parse(endpoint),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(Duration(seconds: FlowSettings.beaconTimeoutSec));

      if (response.statusCode != 200) {
        return BeaconReply.failure('http-${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return BeaconReply.failure('malformed-body');
      }

      final reply = BeaconReply.parse(decoded);
      if (reply.approved && reply.hasUrl) {
        await _vault.storePortalUrl(reply.portalUrl!);
        if (reply.expiresAt != null) {
          await _vault.storePortalExpiry(reply.expiresAt!);
        }
      }
      return reply;
    } on TimeoutException {
      return BeaconReply.failure('timeout');
    } catch (e) {
      return BeaconReply.failure(e.toString());
    }
  }

  Future<String?> readCachedUrl() => _vault.readPortalUrl();
}
