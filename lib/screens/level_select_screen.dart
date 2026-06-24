import 'package:flutter/material.dart';

import '../core/assets.dart';
import '../core/theme.dart';
import '../data/progress.dart';
import '../game/levels.dart';
import 'game_screen.dart';

class LevelSelectScreen extends StatefulWidget {
  const LevelSelectScreen({super.key, required this.progress});

  final Progress progress;

  @override
  State<LevelSelectScreen> createState() => _LevelSelectScreenState();
}

class _LevelSelectScreenState extends State<LevelSelectScreen> {
  Future<void> _play(int number) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            GameScreen(startLevel: number, progress: widget.progress),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(A.bg, fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xCC000000)),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: AppColors.textLight,
                      ),
                      const SizedBox(width: 4),
                      Text('Select Level', style: titleStyle(24)),
                      const Spacer(),
                      Text(
                        '${widget.progress.completedCount}/${LevelFactory.count}',
                        style: const TextStyle(
                          color: AppColors.textLight,
                          fontWeight: FontWeight.bold,
                          shadows: kHeavyTextShadow,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                    ),
                    itemCount: LevelFactory.count,
                    itemBuilder: (context, i) {
                      final number = i + 1;
                      final unlocked = widget.progress.isUnlocked(number);
                      final completed = widget.progress.isCompleted(number);
                      return _LevelTile(
                        number: number,
                        unlocked: unlocked,
                        completed: completed,
                        onTap: unlocked ? () => _play(number) : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.number,
    required this.unlocked,
    required this.completed,
    required this.onTap,
  });

  final int number;
  final bool unlocked;
  final bool completed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: unlocked ? 1 : 0.45,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: unlocked
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.basaltLight, AppColors.basalt],
                  )
                : null,
            color: unlocked ? null : AppColors.basalt,
            border: Border.all(
              color: completed ? AppColors.lavaBright : AppColors.stroke,
              width: 2,
            ),
            boxShadow: [
              if (completed)
                const BoxShadow(color: AppColors.lava, blurRadius: 10),
            ],
          ),
          child: Stack(
            children: [
              Center(
                child: unlocked
                    ? Text(
                        '$number',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textLight,
                          shadows: kHeavyTextShadow,
                        ),
                      )
                    : const Icon(Icons.lock, color: Colors.white54),
              ),
              if (completed)
                const Positioned(
                  top: 4,
                  right: 4,
                  child: Icon(
                    Icons.local_fire_department,
                    color: AppColors.lavaBright,
                    size: 18,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
