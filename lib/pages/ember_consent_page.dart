import 'package:flutter/material.dart';

import '../boot/flow_settings.dart';
import '../core/theme.dart';
import '../flow/ember_push_hub.dart';
import '../flow/local_vault.dart';
import '../flow/net_pulse.dart';
import 'portal_stage.dart';

/// Push opt-in promo shown before the WebView portal opens.
/// Full-bleed orientation-aware background image with Accept / Skip buttons.
class EmberConsentPage extends StatefulWidget {
  const EmberConsentPage({
    super.key,
    required this.vault,
    required this.pushHub,
    required this.pulse,
    required this.portalUrl,
  });

  final LocalVault vault;
  final EmberPushHub pushHub;
  final NetPulse pulse;
  final String portalUrl;

  @override
  State<EmberConsentPage> createState() => _EmberConsentPageState();
}

class _EmberConsentPageState extends State<EmberConsentPage> {
  bool _busy = false;

  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.pushHub.requestPermission();
    if (!mounted) return;
    final granted = widget.vault.isPromoGranted();
    if (!granted) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await widget.vault
          .storePromoSkipUntil(nowSec + FlowSettings.promoRetryWindowSec);
    }
    if (!mounted) return;
    _toPortal();
  }

  Future<void> _skip() async {
    if (_busy) return;
    setState(() => _busy = true);
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await widget.vault
        .storePromoSkipUntil(nowSec + FlowSettings.promoRetryWindowSec);
    if (!mounted) return;
    _toPortal();
  }

  void _toPortal() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PortalStage(
          url: widget.portalUrl,
          vault: widget.vault,
          pushHub: widget.pushHub,
          pulse: widget.pulse,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final bgAsset = landscape
        ? 'assets/Horizontal_Notifications_Screen.webp'
        : 'assets/Vertical_Notifications_Screen.webp';

    return Scaffold(
      backgroundColor: AppColors.basalt,
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(bgAsset, fit: BoxFit.cover),
            // Portrait layout: full-width column at the bottom
            if (!landscape)
              Positioned(
                left: size.width * 0.08,
                right: size.width * 0.08,
                bottom: size.height * 0.07,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _AcceptButton(enabled: !_busy, onTap: _accept),
                    const SizedBox(height: 18),
                    _SkipLink(enabled: !_busy, onTap: _skip),
                  ],
                ),
              )
            else
              // Landscape layout: narrower, centered at the bottom
              Positioned(
                left: 0,
                right: 0,
                bottom: size.height * 0.06,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: size.width * 0.32,
                      child: _AcceptButton(
                          enabled: !_busy, onTap: _accept, compact: true),
                    ),
                    const SizedBox(height: 8),
                    _SkipLink(enabled: !_busy, onTap: _skip, compact: true),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Accept button — pulsing glow, scale on press
// ─────────────────────────────────────────────
class _AcceptButton extends StatefulWidget {
  const _AcceptButton({
    required this.enabled,
    required this.onTap,
    this.compact = false,
  });

  final bool enabled;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_AcceptButton> createState() => _AcceptButtonState();
}

class _AcceptButtonState extends State<_AcceptButton>
    with SingleTickerProviderStateMixin {
  bool _down = false;
  late final AnimationController _glowCtrl;
  late final Animation<double> _glowAnim;

  @override
  void initState() {
    super.initState();
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _glowAnim = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _glowCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _glowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: widget.enabled
          ? (_) {
              setState(() => _down = false);
              widget.onTap();
            }
          : null,
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedBuilder(
        animation: _glowAnim,
        builder: (_, _) => AnimatedScale(
          scale: _down ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 80),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
                vertical: widget.compact ? 12 : 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _down
                    ? [const Color(0xFFE6A800), const Color(0xFFCC8800)]
                    : [const Color(0xFFFFCC00), const Color(0xFFFF9900)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(50),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF9900).withValues(
                      alpha: _down ? 0.2 : _glowAnim.value),
                  blurRadius: _down ? 8 : 14 + _glowAnim.value * 18,
                  spreadRadius: _down ? 0 : _glowAnim.value * 4,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Text(
                'Accept',
                style: TextStyle(
                  color: const Color(0xFF1A0A00),
                  fontSize: widget.compact ? 16 : 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Skip link — fades on press
// ─────────────────────────────────────────────
class _SkipLink extends StatefulWidget {
  const _SkipLink({
    required this.enabled,
    required this.onTap,
    this.compact = false,
  });

  final bool enabled;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_SkipLink> createState() => _SkipLinkState();
}

class _SkipLinkState extends State<_SkipLink> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: widget.enabled
          ? (_) {
              setState(() => _down = false);
              widget.onTap();
            }
          : null,
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedOpacity(
        opacity: _down ? 0.5 : 0.85,
        duration: const Duration(milliseconds: 80),
        child: Padding(
          padding: EdgeInsets.symmetric(
              vertical: widget.compact ? 4 : 8),
          child: Center(
            child: Text(
              'Skip',
              style: TextStyle(
                color: Colors.white,
                fontSize: widget.compact ? 16 : 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                shadows: const [
                  Shadow(
                    color: Colors.black54,
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
