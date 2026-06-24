import 'package:flutter/material.dart';

import '../core/assets.dart';
import '../core/theme.dart';
import '../game/engine.dart';

/// Renders a single board cell, reflecting whether lava has reached it.
class TileView extends StatelessWidget {
  const TileView({
    super.key,
    required this.cell,
    required this.size,
    required this.reached,
  });

  final Cell cell;
  final double size;
  final bool reached;

  @override
  Widget build(BuildContext context) {
    // Empty gap.
    if (cell == Cell.empty) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Container(
            width: size * 0.5,
            height: size * 0.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.25),
            ),
          ),
        ),
      );
    }

    // Village burning — special blinking widget.
    if (cell == Cell.village && reached) {
      return _BurningVillage(size: size);
    }

    // Village safe — neutral hex + circular village overlay + green ring.
    if (cell == Cell.village) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.all(size * 0.03),
              child: Image.asset(A.neutral, fit: BoxFit.contain),
            ),
            Center(
              child: SizedBox(
                width: size * 0.62,
                height: size * 0.62,
                child: ClipOval(
                  child: Image.asset(A.village, fit: BoxFit.cover),
                ),
              ),
            ),
            Center(
              child: SizedBox(
                width: size * 0.64,
                height: size * 0.64,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: const Color(0xFF66FF66), width: 2),
                    boxShadow: const [
                      BoxShadow(color: Color(0x8800CC44), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // All other tiles.
    final asset = _assetFor()!;
    final glow = cell == Cell.crater && reached;

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: glow
            ? const BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.lavaBright,
                    blurRadius: 22,
                    spreadRadius: -2,
                  ),
                ],
              )
            : const BoxDecoration(),
        child: Padding(
          padding: EdgeInsets.all(size * 0.03),
          child: Image.asset(asset, fit: BoxFit.contain),
        ),
      ),
    );
  }

  String? _assetFor() {
    switch (cell) {
      case Cell.empty:
        return null;
      case Cell.source:
        return A.active;
      case Cell.crater:
        return A.aim;
      case Cell.barrier:
        return A.barrier;
      case Cell.village:
        return reached ? A.onfire : A.village;
      case Cell.plate:
        return reached ? A.onfire : A.neutral;
    }
  }
}

/// Village tile that blinks red when lava has reached it.
class _BurningVillage extends StatefulWidget {
  const _BurningVillage({required this.size});
  final double size;

  @override
  State<_BurningVillage> createState() => _BurningVillageState();
}

class _BurningVillageState extends State<_BurningVillage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Base: neutral hex plate.
          Padding(
            padding: EdgeInsets.all(s * 0.03),
            child: Image.asset(A.neutral, fit: BoxFit.contain),
          ),
          // Village art (circular clip).
          Center(
            child: SizedBox(
              width: s * 0.62,
              height: s * 0.62,
              child: ClipOval(
                child: Image.asset(A.village, fit: BoxFit.cover),
              ),
            ),
          ),
          // Pulsing red overlay — signals danger.
          AnimatedBuilder(
            animation: _anim,
            builder: (context, _) {
              return Center(
                child: SizedBox(
                  width: s * 0.64,
                  height: s * 0.64,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red
                          .withValues(alpha: 0.55 * _anim.value),
                      border: Border.all(
                        color: Colors.red
                            .withValues(alpha: 0.4 + 0.6 * _anim.value),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red
                              .withValues(alpha: 0.6 * _anim.value),
                          blurRadius: 14,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          // ⚠ warning icon in the centre.
          Center(
            child: Icon(
              Icons.warning_amber_rounded,
              color: Colors.white,
              size: s * 0.32,
              shadows: const [
                Shadow(color: Colors.red, blurRadius: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
