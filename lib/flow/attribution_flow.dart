import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:appsflyer_sdk/appsflyer_sdk.dart';
import 'package:flutter/foundation.dart';

import '../boot/attribution_keys.dart';
import '../boot/flow_settings.dart';
import 'lava_http.dart';

/// AppsFlyer attribution orchestrator.
///
/// Wires up the SDK callbacks, collects install / deep link payloads
/// and assembles the body that gets POSTed to the beacon endpoint.
///
/// The "organic false-positive" recovery is implemented exactly as
/// required by the TZ — if the first `onInstallConversionData`
/// reports `af_status == "Organic"`, we wait `organicRecheckSec`
/// seconds and re-fetch attribution through the GCD REST endpoint.
class AttributionFlow {
  AppsflyerSdk? _sdk;

  Map<String, dynamic>? _installPayload;
  Map<String, dynamic>? _deepLinkPayload;
  Map<String, dynamic>? _appOpenPayload;

  final Completer<Map<String, dynamic>> _installArrived = Completer();
  final Completer<void> _deepLinkSettled = Completer();
  bool _ready = false;

  Future<void> warmUp() async {
    if (_ready) return;
    _ready = true;

    final options = AppsFlyerOptions(
      afDevKey: FlowSettings.devKey,
      appId: FlowSettings.iosStoreId,
      showDebug: kDebugMode,
      timeToWaitForATTUserAuthorization: 10,
      manualStart: false,
    );
    _sdk = AppsflyerSdk(options);

    _sdk!.onInstallConversionData(_onInstallConversion);
    _sdk!.onAppOpenAttribution(_onAppOpenAttribution);
    _sdk!.onDeepLinking(_onDeepLink);

    await _sdk!.initSdk(
      registerConversionDataCallback: true,
      registerOnAppOpenAttributionCallback: true,
      registerOnDeepLinkingCallback: true,
    );
  }

  void _onInstallConversion(dynamic data) async {
    Map<String, dynamic>? payload;
    if (data is Map) {
      final inner = data['payload'] ?? data['data'] ?? data;
      if (inner is Map) {
        payload = Map<String, dynamic>.from(inner);
      }
    }

    if (payload != null && payload['af_status'] == 'Organic') {
      if (kDebugMode) {
        debugPrint(
            '[AttributionFlow] organic on first callback — re-checking via GCD');
      }
      await Future.delayed(
          Duration(seconds: FlowSettings.organicRecheckSec));
      final retry = await _fetchGcd();
      _installPayload = retry ?? payload;
    } else {
      _installPayload = payload ?? const <String, dynamic>{};
    }

    if (!_installArrived.isCompleted) {
      _installArrived.complete(_installPayload ?? const <String, dynamic>{});
    }
  }

  void _onAppOpenAttribution(dynamic data) {
    if (data is Map) {
      final inner = data['payload'] ?? data['data'] ?? data;
      if (inner is Map) {
        _appOpenPayload = Map<String, dynamic>.from(inner);
      }
    }
  }

  void _onDeepLink(DeepLinkResult result) {
    final click = result.deepLink?.clickEvent;
    if (click != null) {
      _deepLinkPayload = Map<String, dynamic>.from(click);
    }
    if (!_deepLinkSettled.isCompleted) _deepLinkSettled.complete();
  }

  Future<Map<String, dynamic>?> _fetchGcd() async {
    try {
      final uid = await readUid();
      if (uid == null || uid.isEmpty) return null;
      final appId =
          Platform.isIOS ? FlowSettings.iosStoreId : FlowSettings.bundleId;
      final url = buildGcdUrl(appId, uid);
      final response = await lavaHttp.get(
        Uri.parse(url),
        headers: {'authorization': 'Bearer ${FlowSettings.devKey}'},
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return null;
  }

  /// Wait for the install conversion callback.
  Future<Map<String, dynamic>> awaitInstallPayload({Duration? timeout}) async {
    timeout ??=
        Duration(seconds: FlowSettings.firstLaunchAttributionTimeoutSec);
    return _installArrived.future
        .timeout(timeout, onTimeout: () => const <String, dynamic>{});
  }

  /// Wait for the deep-link callback (or the configured timeout).
  Future<void> awaitDeepLink({Duration? timeout}) async {
    timeout ??= Duration(seconds: FlowSettings.deepLinkTimeoutSec);
    await _deepLinkSettled.future.timeout(timeout, onTimeout: () {});
  }

  Future<String?> readUid() async {
    if (_sdk == null) return null;
    try {
      return await _sdk!.getAppsFlyerUID();
    } catch (_) {
      return null;
    }
  }

  /// Assemble the beacon body. Order matters per TZ:
  /// 1) install payload as-is,
  /// 2) deep-link fields (only if not already present),
  /// 3) app-open fields (only if not already present),
  /// 4) device-side identifiers — overwrite duplicates.
  Future<Map<String, dynamic>> assembleBody({
    required String locale,
    String? pushToken,
  }) async {
    final body = <String, dynamic>{};
    body.addAll(_installPayload ?? const <String, dynamic>{});
    _deepLinkPayload?.forEach((k, v) => body.putIfAbsent(k, () => v));
    _appOpenPayload?.forEach((k, v) => body.putIfAbsent(k, () => v));

    body['af_id'] = await readUid() ?? '';
    body['bundle_id'] = FlowSettings.bundleId;
    body['os'] = Platform.isAndroid ? 'Android' : 'iOS';
    body['store_id'] = FlowSettings.storeId;
    body['locale'] = locale;

    if (pushToken != null && pushToken.isNotEmpty) {
      body['push_token'] = pushToken;
    }
    final sender = FlowSettings.firebaseSenderId;
    if (sender.isNotEmpty) {
      body['firebase_project_id'] = sender;
    }

    if (kDebugMode) {
      debugPrint('[AttributionFlow] body=${jsonEncode(body)}');
    }
    return body;
  }
}
