import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme.dart';
import 'flow/attribution_flow.dart';
import 'flow/beacon_remote.dart';
import 'flow/ember_push_hub.dart';
import 'flow/lava_http.dart';
import 'flow/local_vault.dart';
import 'flow/net_pulse.dart';
import 'pages/ignition_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase + App Check. If Firebase isn't configured (e.g. running
  // a local debug build without google-services.json) we swallow the
  // failure so the native game path still works.
  try {
    await Firebase.initializeApp();
    await FirebaseAppCheck.instance.activate(
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
    );
  } catch (_) {}

  await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  await lavaHttp.warmUp();

  final vault = LocalVault();
  await vault.warmUp();

  final pulse = NetPulse();
  final attribution = AttributionFlow();
  final beacon = BeaconRemote(vault);
  final pushHub = EmberPushHub(vault);

  runApp(EruptionRushApp(
    vault: vault,
    pulse: pulse,
    attribution: attribution,
    beacon: beacon,
    pushHub: pushHub,
  ));
}

class EruptionRushApp extends StatelessWidget {
  const EruptionRushApp({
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
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Eruption Rush',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: IgnitionGate(
        vault: vault,
        pulse: pulse,
        attribution: attribution,
        beacon: beacon,
        pushHub: pushHub,
      ),
    );
  }
}
