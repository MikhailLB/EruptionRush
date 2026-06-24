import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/assets.dart';
import '../core/theme.dart';
import '../data/progress.dart';
import '../widgets/lava_button.dart';
import 'level_select_screen.dart';
import 'web_screen.dart';

const String kPrivacyUrl = 'https://eruptionrush.com/privacy-policy.html';
const String kSupportUrl = 'https://eruptionrush.com/support.html';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, required this.progress});

  final Progress progress;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  @override
  void initState() {
    super.initState();
    // The game itself is strictly vertical.
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  void _openLevels() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LevelSelectScreen(progress: widget.progress),
      ),
    );
    setState(() {}); // refresh progress badges on return
  }

  void _openWeb(String title, String url) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WebScreen(title: title, url: url)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(A.bg, fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000000), Color(0xCC000000)],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  Image.asset(A.logo, fit: BoxFit.contain),
                  const SizedBox(height: 8),
                  const Text(
                    'Shift the tectonic plates.\nGuide the lava to the crater.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textLight,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      shadows: kHeavyTextShadow,
                    ),
                  ),
                  const Spacer(flex: 2),
                  LavaButton(
                    label: 'PLAY',
                    icon: Icons.play_arrow_rounded,
                    width: 220,
                    onTap: _openLevels,
                  ),
                  const SizedBox(height: 16),
                  LavaButton(
                    label: 'LEVELS',
                    icon: Icons.grid_view_rounded,
                    width: 220,
                    onTap: _openLevels,
                  ),
                  const Spacer(flex: 3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: LavaButton(
                          label: 'PRIVACY POLICY',
                          compact: true,
                          onTap: () =>
                              _openWeb('Privacy Policy', kPrivacyUrl),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LavaButton(
                          label: 'SUPPORT',
                          compact: true,
                          onTap: () => _openWeb('Support', kSupportUrl),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
