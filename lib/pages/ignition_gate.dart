import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../boot/flow_settings.dart';
import '../core/assets.dart';
import '../core/theme.dart';
import '../flow/attribution_flow.dart';
import '../flow/beacon_remote.dart';
import '../flow/ember_push_hub.dart';
import '../flow/local_vault.dart';
import '../flow/net_pulse.dart';
import '../model/launch_path.dart';
import '../screens/loading_screen.dart';
import 'ember_consent_page.dart';
import 'offline_ember_page.dart';
import 'portal_stage.dart' deferred as portal;

/// Boot orchestrator.
///
/// Reads the cached [LaunchPath] and runs the matching boot path:
///   * undecided → ask backend, persist a decision, route accordingly
///   * gray      → refresh attribution, possibly route through the promo
///   * white     → hand off to the native game loader
class IgnitionGate extends StatefulWidget {
  const IgnitionGate({
    super.key,
    required this.vault,
    required this.pulse,
    required this.attribution,
    required this.beacon,
    required this.pushHub,
  });

  final LocalVault vault;
  final NetPulse pulse;
  final AttributionFlow attribution;
  final BeaconRemote beacon;
  final EmberPushHub pushHub;

  @override
  State<IgnitionGate> createState() => _IgnitionGateState();
}

class _IgnitionGateState extends State<IgnitionGate>
    with TickerProviderStateMixin {
  bool _navigated = false;
  late final AnimationController _bar;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    _bar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addListener(() {
        if (mounted) setState(() {});
      });
    _bar.animateTo(0.72, curve: Curves.easeOutCubic);
    _run();
  }

  @override
  void dispose() {
    widget.pushHub.onTokenRotated = null;
    _bar.dispose();
    super.dispose();
  }

  Future<void> _fillBar() async {
    if (!mounted) return;
    await _bar.animateTo(1.0, duration: const Duration(milliseconds: 320));
    await Future.delayed(const Duration(milliseconds: 220));
  }

  Future<void> _run() async {
    widget.pushHub.onTokenRotated = _onTokenRotated;
    try {
      await widget.pushHub.warmUp();
    } catch (_) {}

    final path = widget.vault.readLaunchPath();
    switch (path) {
      case LaunchPath.gray:
        await _runReturningGray();
        break;
      case LaunchPath.white:
        await _runReturningWhite();
        break;
      case LaunchPath.undecided:
        await _runFirstLaunch();
        break;
    }
  }

  Future<void> _runFirstLaunch() async {
    if (!await widget.pulse.isReachable()) {
      await _gotoOffline();
      return;
    }

    try {
      await widget.attribution.warmUp();
    } catch (_) {}

    await Future.wait([
      widget.attribution.awaitInstallPayload(
        timeout:
            Duration(seconds: FlowSettings.firstLaunchAttributionTimeoutSec),
      ),
      widget.attribution.awaitDeepLink(),
    ]);

    final locale = Platform.localeName.replaceAll('-', '_');
    final body = await widget.attribution.assembleBody(
      locale: locale,
      pushToken: widget.pushHub.token,
    );
    final reply = await widget.beacon.dispatch(body);

    if (reply.approved && reply.hasUrl) {
      await widget.vault.storeLaunchPath(LaunchPath.gray);
      await _fillBar();
      _gotoPortal(reply.portalUrl!);
    } else {
      await widget.vault.storeLaunchPath(LaunchPath.white);
      await _fillBar();
      _gotoGame();
    }
  }

  Future<void> _runReturningGray() async {
    if (!await widget.pulse.isReachable()) {
      await _fillBar();
      await _gotoOffline();
      return;
    }

    // Cold-start push URL takes priority over anything.
    final pushUrl = await widget.vault.takePushUrl();
    if (pushUrl != null && pushUrl.isNotEmpty) {
      await _fillBar();
      _gotoPortal(pushUrl);
      return;
    }

    final cachedUrl = await widget.beacon.readCachedUrl();

    try {
      await widget.attribution.warmUp();
    } catch (_) {}

    await Future.wait([
      widget.attribution.awaitInstallPayload(
        timeout:
            Duration(seconds: FlowSettings.warmStartAttributionTimeoutSec),
      ),
      widget.attribution.awaitDeepLink(),
    ]);

    final locale = Platform.localeName.replaceAll('-', '_');
    final body = await widget.attribution.assembleBody(
      locale: locale,
      pushToken: widget.pushHub.token,
    );
    final reply = await widget.beacon.dispatch(body);

    await _fillBar();
    if (!mounted) return;

    if (reply.approved && reply.hasUrl) {
      _gotoPortal(reply.portalUrl!);
      return;
    }

    if (cachedUrl != null && cachedUrl.isNotEmpty) {
      _gotoPortal(cachedUrl);
      return;
    }

    await _gotoOffline();
  }

  Future<void> _runReturningWhite() async {
    await _fillBar();
    if (!mounted) return;
    _gotoGame();
  }

  void _onTokenRotated(String token) async {
    final locale = Platform.localeName.replaceAll('-', '_');
    try {
      final body = await widget.attribution
          .assembleBody(locale: locale, pushToken: token);
      await widget.beacon.dispatch(body);
    } catch (e) {
      if (kDebugMode) debugPrint('[IgnitionGate] token refresh post failed: $e');
    }
  }

  void _gotoPortal(String url) async {
    if (_navigated) return;
    _navigated = true;
    await portal.loadLibrary();
    if (!mounted) return;
    if (widget.vault.shouldOfferPromo()) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => EmberConsentPage(
          vault: widget.vault,
          pushHub: widget.pushHub,
          pulse: widget.pulse,
          portalUrl: url,
        ),
      ));
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => portal.PortalStage(
          url: url,
          vault: widget.vault,
          pushHub: widget.pushHub,
          pulse: widget.pulse,
        ),
      ));
    }
  }

  Future<void> _gotoOffline() async {
    if (_navigated) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => OfflineEmberPage(
        retryBuilder: (_) => IgnitionGate(
          vault: widget.vault,
          pulse: widget.pulse,
          attribution: widget.attribution,
          beacon: widget.beacon,
          pushHub: widget.pushHub,
        ),
      ),
    ));
  }

  void _gotoGame() {
    if (_navigated) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => const LoadingScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.basalt,
      body: OrientationBuilder(
        builder: (context, orientation) {
          final landscape = orientation == Orientation.landscape;
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                landscape ? A.loadingHorizontal : A.loadingVertical,
                fit: BoxFit.cover,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xCC0F0907)],
                  ),
                ),
              ),
              SafeArea(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      left: landscape ? 90 : 36,
                      right: landscape ? 90 : 36,
                      bottom: 28,
                      child: _IgnitionBar(value: _bar.value),
                    ),
                    Positioned(
                      left: landscape ? 90 : 36,
                      right: landscape ? 90 : 36,
                      bottom: 62,
                      child: Text(
                        'Loading…',
                        textAlign: TextAlign.center,
                        style: titleStyle(landscape ? 22 : 24),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _IgnitionBar extends StatelessWidget {
  const _IgnitionBar({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stroke, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.ember,
                    AppColors.lava,
                    AppColors.lavaBright,
                  ],
                ),
                boxShadow: [
                  BoxShadow(color: AppColors.lava, blurRadius: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
