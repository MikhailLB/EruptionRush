import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/assets.dart';
import '../core/theme.dart';
import '../data/progress.dart';
import 'menu_screen.dart';

/// First screen shown on launch. Works in both orientations, shows a
/// left-to-right progress bar that only reaches 100% right before the game
/// starts, plus an animated "Loading..." label.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _bar;
  late final AnimationController _dots;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // Allow both orientations while on the loading screen.
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);

    _bar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addListener(() => setState(() {}));
    _dots = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    // Creep up to 85% while assets load.
    _bar.animateTo(0.85, curve: Curves.easeOut);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _boot();
    }
  }

  Future<void> _boot() async {
    final stopwatch = Stopwatch()..start();

    // Preload heavy artwork so gameplay is smooth.
    await Future.wait([
      for (final path in A.all) precacheImage(AssetImage(path), context),
    ]);
    final progress = await Progress.load();

    // Keep the splash visible for a minimum, pleasant duration.
    final elapsed = stopwatch.elapsedMilliseconds;
    const minMs = 2400;
    if (elapsed < minMs) {
      await Future.delayed(Duration(milliseconds: minMs - elapsed));
    }
    if (!mounted) return;

    // Fill to 100% only at the very last moment before launch.
    await _bar.animateTo(1.0, duration: const Duration(milliseconds: 360));
    await Future.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;

    await Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, a, b) => MenuScreen(progress: progress),
        transitionsBuilder: (_, anim, b, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _bar.dispose();
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: OrientationBuilder(
        builder: (context, orientation) {
          final isPortrait = orientation == Orientation.portrait;
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                isPortrait ? A.loadingVertical : A.loadingHorizontal,
                fit: BoxFit.cover,
              ),
              // Subtle darkening at the bottom for legibility.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xCC000000)],
                  ),
                ),
              ),
              SafeArea(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Progress bar pinned to the bottom.
                    Positioned(
                      left: isPortrait ? 36 : 90,
                      right: isPortrait ? 36 : 90,
                      bottom: 28,
                      child: _ProgressBar(value: _bar.value),
                    ),
                    // "Loading..." just above the progress bar.
                    Positioned(
                      left: isPortrait ? 36 : 90,
                      right: isPortrait ? 36 : 90,
                      bottom: 62,
                      child: _LoadingLabel(controller: _dots),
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

class _LoadingLabel extends StatelessWidget {
  const _LoadingLabel({required this.controller});
  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final dotCount = (controller.value * 4).floor() % 4;
        final dots = '.' * dotCount;
        return Text(
          'Loading$dots',
          textAlign: TextAlign.center,
          style: titleStyle(28),
        );
      },
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});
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
