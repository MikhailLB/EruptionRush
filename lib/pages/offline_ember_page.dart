import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Shown whenever the gray flow loses connectivity.
/// Full-bleed orientation-aware background image with a styled retry tile.
class OfflineEmberPage extends StatefulWidget {
  const OfflineEmberPage({super.key, required this.retryBuilder});

  final WidgetBuilder retryBuilder;

  @override
  State<OfflineEmberPage> createState() => _OfflineEmberPageState();
}

class _OfflineEmberPageState extends State<OfflineEmberPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await Future.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: widget.retryBuilder));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final bgAsset = landscape
        ? 'assets/Horizontal_Nowifi_Screen.webp'
        : 'assets/Vertical_Nowifi_Screen.webp';

    return Scaffold(
      backgroundColor: AppColors.basalt,
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(bgAsset, fit: BoxFit.cover),
            // Retry button anchored at the bottom
            Positioned(
              left: landscape ? size.width * 0.28 : 28,
              right: landscape ? size.width * 0.28 : 28,
              bottom: size.height * 0.07,
              child: _RetryTile(retrying: _retrying, onTap: _retry, glow: _glow),
            ),
          ],
        ),
      ),
    );
  }
}

class _RetryTile extends StatefulWidget {
  const _RetryTile({
    required this.retrying,
    required this.onTap,
    required this.glow,
  });

  final bool retrying;
  final VoidCallback onTap;
  final Animation<double> glow;

  @override
  State<_RetryTile> createState() => _RetryTileState();
}

class _RetryTileState extends State<_RetryTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.retrying ? null : (_) => setState(() => _down = true),
      onTapUp: widget.retrying
          ? null
          : (_) {
              setState(() => _down = false);
              widget.onTap();
            },
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: AnimatedBuilder(
          animation: widget.glow,
          builder: (_, _) => Container(
            height: 58,
            decoration: BoxDecoration(
              gradient: widget.retrying
                  ? null
                  : LinearGradient(
                      colors: [
                        AppColors.ember
                            .withValues(alpha: 0.85 + widget.glow.value * 0.15),
                        AppColors.lavaBright,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              color: widget.retrying
                  ? AppColors.lava.withValues(alpha: 0.3)
                  : null,
              borderRadius: BorderRadius.circular(14),
              boxShadow: widget.retrying
                  ? []
                  : [
                      BoxShadow(
                        color: AppColors.lava.withValues(
                            alpha: 0.45 + widget.glow.value * 0.35),
                        blurRadius: 18 + widget.glow.value * 10,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            alignment: Alignment.center,
            child: widget.retrying
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.textLight),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('Reigniting…', style: titleStyle(16)),
                    ],
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.refresh_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text('TRY AGAIN', style: titleStyle(17)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
