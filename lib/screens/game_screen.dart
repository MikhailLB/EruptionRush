import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/assets.dart';
import '../core/theme.dart';
import '../data/progress.dart';
import '../game/engine.dart';
import '../game/levels.dart';
import '../widgets/tile_view.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.startLevel,
    required this.progress,
  });

  final int startLevel;
  final Progress progress;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late int _number;
  late Level _level;
  late Board _board;
  int _moves = 0;
  bool _finished = false;
  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    _loadLevel(widget.startLevel);
  }

  void _loadLevel(int number) {
    _number = number;
    _level = LevelFactory.build(number);
    _board = _level.freshBoard();
    _moves = 0;
    _finished = false;
    _showTutorial = (number == 1);
  }

  int get _movesLeft => _level.moveBudget - _moves;

  void _apply(void Function() shift) {
    if (_finished) return;
    setState(() {
      shift();
      _moves++;
      if (_board.isSolved()) {
        _finished = true;
        widget.progress.markCompleted(_number);
        _showResult(won: true);
      } else if (_movesLeft <= 0) {
        _finished = true;
        _showResult(won: false);
      }
    });
  }

  void _reset() {
    setState(() {
      _board = _level.freshBoard();
      _moves = 0;
      _finished = false;
    });
  }

  void _next() {
    if (_number >= LevelFactory.count) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _loadLevel(_number + 1));
  }

  Future<void> _showResult({required bool won}) async {
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    final hasNext = _number < LevelFactory.count;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ResultDialog(
        won: won,
        moves: _moves,
        isLastLevel: !hasNext,
        onReplay: () {
          Navigator.of(ctx).pop();
          _reset();
        },
        onNext: () {
          Navigator.of(ctx).pop();
          _next();
        },
        onMenu: () {
          Navigator.of(ctx).pop();
          Navigator.of(context).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reached = _board.floodReached();
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(A.bg, fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xD0000000)),
          ),
          SafeArea(
            child: Column(
              children: [
                _topBar(),
                _objective(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: LayoutBuilder(
                      builder: (context, c) {
                        return _BoardView(
                          board: _board,
                          reached: reached,
                          maxWidth: c.maxWidth,
                          maxHeight: c.maxHeight,
                          onRowLeft: (r) => _apply(() => _board.rotateRowLeft(r)),
                          onRowRight: (r) =>
                              _apply(() => _board.rotateRowRight(r)),
                          onColUp: (col) => _apply(() => _board.rotateColUp(col)),
                          onColDown: (col) =>
                              _apply(() => _board.rotateColDown(col)),
                        );
                      },
                    ),
                  ),
                ),
                _legend(),
              ],
            ),
          ),
          if (_showTutorial)
            _TutorialOverlay(onDismiss: () => setState(() => _showTutorial = false)),
        ],
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded),
            color: AppColors.textLight,
          ),
          Text('Level $_number', style: titleStyle(22)),
          const Spacer(),
          _MovesBadge(left: _movesLeft, budget: _level.moveBudget),
          IconButton(
            onPressed: _reset,
            icon: const Icon(Icons.refresh_rounded),
            color: AppColors.textLight,
            tooltip: 'Restart',
          ),
        ],
      ),
    );
  }

  Widget _objective() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Text(
        'Slide the plates to flow lava into the crater — keep it away from villages.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppColors.textLight,
          fontSize: 12.5,
          height: 1.25,
        ),
      ),
    );
  }

  Widget _legend() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 4,
        children: const [
          _LegendItem(asset: A.active, label: 'Vent'),
          _LegendItem(asset: A.aim, label: 'Crater'),
          _LegendItem(asset: A.village, label: 'Village'),
          _LegendItem(asset: A.barrier, label: 'Wall'),
        ],
      ),
    );
  }
}

class _BoardView extends StatelessWidget {
  const _BoardView({
    required this.board,
    required this.reached,
    required this.maxWidth,
    required this.maxHeight,
    required this.onRowLeft,
    required this.onRowRight,
    required this.onColUp,
    required this.onColDown,
  });

  final Board board;
  final Set<int> reached;
  final double maxWidth;
  final double maxHeight;
  final void Function(int row) onRowLeft;
  final void Function(int row) onRowRight;
  final void Function(int col) onColUp;
  final void Function(int col) onColDown;

  @override
  Widget build(BuildContext context) {
    final layoutCols = board.cols + 2;
    final layoutRows = board.rows + 2;
    final cell = math.min(maxWidth / layoutCols, maxHeight / layoutRows);

    Widget gap() => SizedBox(width: cell, height: cell);

    final children = <Widget>[];

    // Top arrows row.
    final topRow = <Widget>[gap()];
    for (var c = 0; c < board.cols; c++) {
      topRow.add(_ArrowButton(
        size: cell,
        quarterTurns: 3,
        onTap: () => onColUp(c),
      ));
    }
    topRow.add(gap());
    children.add(Row(mainAxisSize: MainAxisSize.min, children: topRow));

    // Board rows with side arrows.
    for (var r = 0; r < board.rows; r++) {
      final row = <Widget>[
        _ArrowButton(size: cell, quarterTurns: 2, onTap: () => onRowLeft(r)),
      ];
      for (var c = 0; c < board.cols; c++) {
        row.add(TileView(
          cell: board.at(r, c),
          size: cell,
          reached: reached.contains(board.index(r, c)),
        ));
      }
      row.add(
        _ArrowButton(size: cell, quarterTurns: 0, onTap: () => onRowRight(r)),
      );
      children.add(Row(mainAxisSize: MainAxisSize.min, children: row));
    }

    // Bottom arrows row.
    final bottomRow = <Widget>[gap()];
    for (var c = 0; c < board.cols; c++) {
      bottomRow.add(_ArrowButton(
        size: cell,
        quarterTurns: 1,
        onTap: () => onColDown(c),
      ));
    }
    bottomRow.add(gap());
    children.add(Row(mainAxisSize: MainAxisSize.min, children: bottomRow));

    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.size,
    required this.quarterTurns,
    required this.onTap,
  });

  final double size;
  final int quarterTurns;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size,
        height: size,
        child: Padding(
          padding: EdgeInsets.all(size * 0.16),
          child: RotatedBox(
            quarterTurns: quarterTurns,
            child: Image.asset(A.arrow, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

class _MovesBadge extends StatelessWidget {
  const _MovesBadge({required this.left, required this.budget});
  final int left;
  final int budget;

  @override
  Widget build(BuildContext context) {
    final low = left <= 2;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: low ? AppColors.ember : AppColors.stroke,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.swipe_rounded, size: 16, color: AppColors.lavaBright),
          const SizedBox(width: 6),
          Text(
            'Moves: ${left < 0 ? 0 : left}',
            style: TextStyle(
              color: low ? AppColors.ember : AppColors.textLight,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.asset, required this.label});
  final String asset;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(asset, width: 20, height: 20),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: AppColors.textLight, fontSize: 11),
        ),
      ],
    );
  }
}

class _ResultDialog extends StatelessWidget {
  const _ResultDialog({
    required this.won,
    required this.moves,
    required this.isLastLevel,
    required this.onReplay,
    required this.onNext,
    required this.onMenu,
  });

  final bool won;
  final int moves;
  final bool isLastLevel;
  final VoidCallback onReplay;
  final VoidCallback onNext;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.basaltLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.lava, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              won ? Icons.local_fire_department : Icons.sentiment_dissatisfied,
              color: AppColors.lavaBright,
              size: 56,
            ),
            const SizedBox(height: 8),
            Text(
              won ? 'Level Complete!' : 'Out of Moves',
              style: titleStyle(24),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              won
                  ? 'Solved in $moves moves.'
                  : 'The eruption fizzled. Try again!',
              style: const TextStyle(color: AppColors.textLight),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            if (won && !isLastLevel)
              _DialogButton(
                label: 'NEXT LEVEL',
                icon: Icons.play_arrow_rounded,
                primary: true,
                onTap: onNext,
              ),
            if (won && isLastLevel)
              const Text(
                'You conquered every eruption!',
                style: TextStyle(
                  color: AppColors.lavaBright,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            if (!won)
              _DialogButton(
                label: 'RETRY',
                icon: Icons.refresh_rounded,
                primary: true,
                onTap: onReplay,
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (won)
                  Expanded(
                    child: _DialogButton(
                      label: 'REPLAY',
                      icon: Icons.refresh_rounded,
                      onTap: onReplay,
                    ),
                  ),
                if (won) const SizedBox(width: 10),
                Expanded(
                  child: _DialogButton(
                    label: 'MENU',
                    icon: Icons.home_rounded,
                    onTap: onMenu,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogButton extends StatelessWidget {
  const _DialogButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: primary
                  ? const LinearGradient(
                      colors: [AppColors.lava, AppColors.ember],
                    )
                  : null,
              color: primary ? null : AppColors.basalt,
              border: Border.all(color: AppColors.stroke, width: 2),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 18,
                    color: primary ? Colors.black87 : AppColors.textLight),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: primary ? Colors.black87 : AppColors.textLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tutorial overlay — shown only on Level 1
// ---------------------------------------------------------------------------

class _TutorialOverlay extends StatefulWidget {
  const _TutorialOverlay({required this.onDismiss});
  final VoidCallback onDismiss;

  @override
  State<_TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends State<_TutorialOverlay>
    with SingleTickerProviderStateMixin {
  int _step = 0;
  late final AnimationController _bounce;
  late final Animation<double> _bounceAnim;

  static const _steps = [
    _TutStep(
      icon: Icons.swipe_rounded,
      title: 'Slide the plates',
      body:
          'Tap the arrows around the board to shift an entire row or column.\n'
          'Plates wrap around to the other side — it\'s a loop!',
      arrowHint: true,
    ),
    _TutStep(
      icon: Icons.local_fire_department,
      title: 'Guide the lava',
      body:
          'Lava flows from the Vent through connected plates.\n'
          'Rearrange the plates so lava reaches the Crater.',
      arrowHint: false,
    ),
    _TutStep(
      icon: Icons.shield_rounded,
      title: 'Protect the villages',
      body:
          'Lava must NOT touch a village (green ring).\n'
          'Walls block lava — use them to your advantage.',
      arrowHint: false,
    ),
    _TutStep(
      icon: Icons.timer_rounded,
      title: 'Watch your moves',
      body:
          'Every tap costs one move.\n'
          'Solve the puzzle before you run out of moves!',
      arrowHint: false,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _bounceAnim = Tween(begin: 0.0, end: 10.0).animate(
      CurvedAnimation(parent: _bounce, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  void _next() {
    if (_step < _steps.length - 1) {
      setState(() => _step++);
    } else {
      widget.onDismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_step];
    final isLast = _step == _steps.length - 1;

    return GestureDetector(
      onTap: _next,
      behavior: HitTestBehavior.opaque,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: Color(0xCC000000)),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated arrow hint for step 0
                if (step.arrowHint)
                  AnimatedBuilder(
                    animation: _bounceAnim,
                    builder: (context, child) {
                      return Transform.translate(
                        offset: Offset(_bounceAnim.value, 0),
                        child: child,
                      );
                    },
                    child: Image.asset(A.arrow, width: 72, height: 72),
                  ),
                if (step.arrowHint) const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.basaltLight,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.lava, width: 2),
                    boxShadow: const [
                      BoxShadow(color: AppColors.ember, blurRadius: 24),
                    ],
                  ),
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(step.icon, color: AppColors.lavaBright, size: 44),
                      const SizedBox(height: 10),
                      Text(
                        step.title,
                        style: titleStyle(22),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        step.body,
                        style: const TextStyle(
                          color: AppColors.textLight,
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 18),
                      // Tile legend
                      _TileLegendRow(),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.lava, AppColors.ember],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isLast ? 'LET\'S PLAY!' : 'NEXT  ›',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Colors.black87,
                            fontSize: 16,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_step + 1} / ${_steps.length}',
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TutStep {
  const _TutStep({
    required this.icon,
    required this.title,
    required this.body,
    required this.arrowHint,
  });
  final IconData icon;
  final String title;
  final String body;
  final bool arrowHint;
}

class _TileLegendRow extends StatelessWidget {
  const _TileLegendRow();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: const [
        Divider(color: AppColors.stroke, height: 1),
        SizedBox(height: 10),
        Text(
          'TILE TYPES',
          style: TextStyle(
            color: AppColors.lavaBright,
            fontWeight: FontWeight.w900,
            fontSize: 11,
            letterSpacing: 1.4,
          ),
        ),
        SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          runSpacing: 8,
          children: [
            _TutLegendItem(asset: A.active, label: 'Vent\n(lava source)', color: Colors.orangeAccent),
            _TutLegendItem(asset: A.aim, label: 'Crater\n(reach here!)', color: Colors.amberAccent),
            _TutLegendItem(asset: A.neutral, label: 'Plate\n(movable)', color: Colors.white70),
            _TutLegendItem(asset: A.village, label: 'Village\n(protect!)', color: Color(0xFF66FF66)),
            _TutLegendItem(asset: A.barrier, label: 'Wall\n(blocks lava)', color: Colors.white38),
          ],
        ),
      ],
    );
  }
}

class _TutLegendItem extends StatelessWidget {
  const _TutLegendItem({
    required this.asset,
    required this.label,
    required this.color,
  });
  final String asset;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(asset, width: 36, height: 36),
        const SizedBox(height: 3),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 10, height: 1.3),
        ),
      ],
    );
  }
}
