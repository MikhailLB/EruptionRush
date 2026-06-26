import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'lava_http.dart';
import 'local_vault.dart';

/// Top-level background isolate handler — must remain a top-level
/// function annotated with `@pragma('vm:entry-point')` so it
/// survives the AOT tree-shaker.
@pragma('vm:entry-point')
Future<void> _backgroundPushHandler(RemoteMessage message) async {
  // The OS shows the system notification; nothing to do here.
}

const String kEmberChannelId = 'er_ember_channel';
const String kEmberChannelName = 'Eruption Alerts';

/// Firebase Messaging + local notification glue layer.
class EmberPushHub {
  EmberPushHub(this._vault);

  final LocalVault _vault;
  final FlutterLocalNotificationsPlugin _localPlugin =
      FlutterLocalNotificationsPlugin();

  FirebaseMessaging? _messaging;
  String? _token;
  bool _ready = false;

  /// Fired when a push tap delivers a URL while the app is warm
  /// (foreground or background, NOT cold start).
  void Function(String url)? onWarmPushUrl;

  /// Fired when FCM rotates the token. Used by the boot orchestrator
  /// to re-POST attribution with the fresh token.
  void Function(String token)? onTokenRotated;

  String? get token => _token;

  Future<void> warmUp() async {
    if (_ready) return;
    try {
      await Firebase.initializeApp();
      _messaging = FirebaseMessaging.instance;
      FirebaseMessaging.onBackgroundMessage(_backgroundPushHandler);

      await _setupLocal();

      _token = await _messaging!.getToken();
      _messaging!.onTokenRefresh.listen((t) {
        _token = t;
        onTokenRotated?.call(t);
      });

      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen(_onWarmOpen);

      final cold = await _messaging!.getInitialMessage();
      if (cold != null) _onColdOpen(cold);

      _ready = true;
    } catch (_) {
      // Firebase missing or misconfigured — app still works, push disabled.
    }
  }

  Future<void> _setupLocal() async {
    const android = AndroidInitializationSettings('@drawable/ic_notif_ember');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _localPlugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == null) return;
        try {
          final data = jsonDecode(response.payload!) as Map<String, dynamic>;
          final url = data['url'] as String?;
          if (url != null && url.isNotEmpty) onWarmPushUrl?.call(url);
        } catch (_) {}
      },
    );

    if (Platform.isAndroid) {
      final androidImpl = _localPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          kEmberChannelId,
          kEmberChannelName,
          description: 'Volcanic event alerts and offers',
          importance: Importance.high,
        ),
      );
    }
  }

  /// Pops the OS permission dialog on Android 13+. Persists the
  /// outcome — including a hard "OS denied" flag so we never show
  /// the promo screen again after the user has permanently declined.
  Future<bool> requestPermission() async {
    if (_messaging == null) return false;
    final settings = await _messaging!.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    final status = settings.authorizationStatus;
    final granted = status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;

    await _vault.markPromoGranted(granted);
    if (status == AuthorizationStatus.denied) {
      await _vault.markPromoOsDenied();
    }
    return granted;
  }

  void _onForeground(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    if (!Platform.isAndroid) return;

    AndroidNotificationDetails? details;
    final imageUrl = message.notification?.android?.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      final bitmap = await _fetchBitmap(imageUrl);
      if (bitmap != null) {
        details = AndroidNotificationDetails(
          kEmberChannelId,
          kEmberChannelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_notif_ember',
          styleInformation: BigPictureStyleInformation(
            ByteArrayAndroidBitmap(bitmap),
            largeIcon:
                const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          ),
        );
      }
    }

    details ??= const AndroidNotificationDetails(
      kEmberChannelId,
      kEmberChannelName,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@drawable/ic_notif_ember',
    );

    final payload = message.data.isEmpty ? null : jsonEncode(message.data);
    await _localPlugin.show(
      notification.hashCode,
      notification.title,
      notification.body,
      NotificationDetails(android: details),
      payload: payload,
    );
  }

  void _onWarmOpen(RemoteMessage message) {
    final url = message.data['url'] as String?;
    if (url != null && url.isNotEmpty) onWarmPushUrl?.call(url);
  }

  void _onColdOpen(RemoteMessage message) {
    final url = message.data['url'] as String?;
    if (url != null && url.isNotEmpty) {
      // Cold-start URLs MUST survive a restart — persist them so the
      // gate reads them on first paint.
      _vault.storePushUrl(url);
    }
  }

  Future<Uint8List?> _fetchBitmap(String url) async {
    try {
      final response = await lavaHttp
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return response.bodyBytes;
    } catch (_) {}
    return null;
  }
}
