import 'dart:math';

import 'engine.dart';

/// Deterministic, guaranteed-solvable level generator.
///
/// Strategy:
///  1. Build a SOLVED board: grow a connected region of plates that contains
///     the source and the crater, wall it off with barriers, and drop villages
///     safely outside the walled region.
///  2. Scramble it with N reversible cyclic shifts. Because every shift is
///     invertible, the scrambled board is always solvable in <= N moves.
class LevelFactory {
  static const int count = 40;

  /// Builds level [number] (1-based). The same number always yields the same
  /// puzzle thanks to a fixed seed.
  static Level build(int number) {
    final params = _paramsFor(number);
    final rng = Random(73 * number + 9151);

    // Retry until we get a valid, non-trivial puzzle.
    for (var attempt = 0; attempt < 400; attempt++) {
      final solved = _buildSolved(params, rng);
      if (solved == null) continue;
      if (!solved.isSolved()) continue;

      final scrambled = solved.clone();
      final moves = _scramble(scrambled, params.scramble, rng);
      if (moves == 0) continue;
      if (scrambled.isSolved()) continue; // too easy / already done

      return Level(
        number: number,
        rows: params.rows,
        cols: params.cols,
        initial: scrambled.cells,
        moveBudget: params.scramble + params.slack,
      );
    }

    // Extremely defensive fallback: a tiny solvable board.
    return _fallback(number);
  }

  // --- Solved board construction ---

  static Board? _buildSolved(_Params p, Random rng) {
    final rows = p.rows;
    final cols = p.cols;
    final cells = List<Cell>.filled(rows * cols, Cell.empty);
    int idx(int r, int c) => r * cols + c;

    final total = rows * cols;
    // Region should leave room for walls + villages.
    final targetRegion =
        max(2, (total * p.regionFill).round()).clamp(2, total - 1);

    // Grow a connected region from a random start.
    final start = rng.nextInt(total);
    final region = <int>{start};
    final frontier = <int>[start];
    while (region.length < targetRegion && frontier.isNotEmpty) {
      final pick = frontier.removeAt(rng.nextInt(frontier.length));
      final r = pick ~/ cols;
      final c = pick % cols;
      final neigh = <int>[];
      if (r > 0) neigh.add(idx(r - 1, c));
      if (r < rows - 1) neigh.add(idx(r + 1, c));
      if (c > 0) neigh.add(idx(r, c - 1));
      if (c < cols - 1) neigh.add(idx(r, c + 1));
      neigh.shuffle(rng);
      for (final n in neigh) {
        if (!region.contains(n)) {
          region.add(n);
          frontier.add(n);
          if (region.length >= targetRegion) break;
        }
      }
    }

    if (region.length < 2) return null;

    // Place plates on the region.
    for (final i in region) {
      cells[i] = Cell.plate;
    }

    // Source and crater: two well-separated region cells.
    final regionList = region.toList()..shuffle(rng);
    final source = regionList.first;
    int crater = regionList.last;
    // Prefer a crater that isn't the source.
    if (crater == source && regionList.length > 1) {
      crater = regionList[1];
    }
    if (crater == source) return null;
    cells[source] = Cell.source;
    cells[crater] = Cell.crater;

    // Wall: every non-region cell adjacent to the region becomes a barrier.
    final wall = <int>{};
    for (final i in region) {
      final r = i ~/ cols;
      final c = i % cols;
      for (final n in _ortho(r, c, rows, cols)) {
        if (!region.contains(n)) wall.add(n);
      }
    }
    for (final i in wall) {
      cells[i] = Cell.barrier;
    }

    // Candidate cells for villages: outside region, not part of the wall,
    // hence guaranteed not adjacent to any plate.
    final freeCells = <int>[];
    for (var i = 0; i < total; i++) {
      if (!region.contains(i) && !wall.contains(i)) freeCells.add(i);
    }
    freeCells.shuffle(rng);

    var placedVillages = 0;
    for (final i in freeCells) {
      if (placedVillages >= p.villages) break;
      cells[i] = Cell.village;
      placedVillages++;
    }
    if (placedVillages < p.villages) {
      // Not enough safe room for the required villages.
      return null;
    }

    return Board(rows, cols, cells);
  }

  static Iterable<int> _ortho(int r, int c, int rows, int cols) sync* {
    if (r > 0) yield (r - 1) * cols + c;
    if (r < rows - 1) yield (r + 1) * cols + c;
    if (c > 0) yield r * cols + (c - 1);
    if (c < cols - 1) yield r * cols + (c + 1);
  }

  // --- Scrambling ---

  static int _scramble(Board board, int depth, Random rng) {
    var applied = 0;
    int lastKind = -1;
    int lastLine = -1;
    for (var i = 0; i < depth; i++) {
      // 0: rowLeft, 1: rowRight, 2: colUp, 3: colDown
      final kind = rng.nextInt(4);
      final isRow = kind < 2;
      final line = isRow ? rng.nextInt(board.rows) : rng.nextInt(board.cols);

      // Avoid immediately undoing the previous move.
      if (_isInverse(kind, line, lastKind, lastLine)) {
        i--;
        continue;
      }

      switch (kind) {
        case 0:
          board.rotateRowLeft(line);
          break;
        case 1:
          board.rotateRowRight(line);
          break;
        case 2:
          board.rotateColUp(line);
          break;
        case 3:
          board.rotateColDown(line);
          break;
      }
      lastKind = kind;
      lastLine = line;
      applied++;
    }
    return applied;
  }

  static bool _isInverse(int kind, int line, int lastKind, int lastLine) {
    if (line != lastLine) return false;
    return (kind == 0 && lastKind == 1) ||
        (kind == 1 && lastKind == 0) ||
        (kind == 2 && lastKind == 3) ||
        (kind == 3 && lastKind == 2);
  }

  // --- Difficulty curve ---

  static _Params _paramsFor(int number) {
    final n = number.clamp(1, count);
    // Smoothly grow the board and complexity across 40 levels.
    final int rows;
    final int cols;
    final int villages;
    final int scramble;
    final double regionFill;

    if (n <= 6) {
      rows = 3;
      cols = 3;
      villages = n <= 2 ? 0 : 1;
      scramble = 2 + n ~/ 2; // 2..5
      regionFill = 0.7;
    } else if (n <= 12) {
      rows = 4;
      cols = 4;
      villages = 1;
      scramble = 4 + (n - 6); // 5..10
      regionFill = 0.62;
    } else if (n <= 18) {
      rows = 5;
      cols = 4;
      villages = 2;
      scramble = 7 + (n - 12); // 8..13
      regionFill = 0.6;
    } else if (n <= 24) {
      rows = 5;
      cols = 5;
      villages = 2;
      scramble = 9 + (n - 18); // 10..15
      regionFill = 0.58;
    } else if (n <= 30) {
      rows = 6;
      cols = 5;
      villages = 3;
      scramble = 11 + (n - 24); // 12..17
      regionFill = 0.55;
    } else if (n <= 35) {
      rows = 6;
      cols = 6;
      villages = 3;
      scramble = 13 + (n - 30); // 14..18
      regionFill = 0.52;
    } else {
      rows = 7;
      cols = 6;
      villages = 4;
      scramble = 16 + (n - 35); // 17..21
      regionFill = 0.5;
    }

    final slack = (scramble * 0.5).ceil() + 3;
    return _Params(
      rows: rows,
      cols: cols,
      villages: villages,
      scramble: scramble,
      slack: slack,
      regionFill: regionFill,
    );
  }

  static Level _fallback(int number) {
    // 3x3 with a guaranteed solvable single shift.
    final cells = <Cell>[
      Cell.source, Cell.plate, Cell.crater, //
      Cell.barrier, Cell.barrier, Cell.barrier, //
      Cell.empty, Cell.empty, Cell.empty, //
    ];
    final board = Board(3, 3, cells);
    board.rotateRowRight(0);
    return Level(
      number: number,
      rows: 3,
      cols: 3,
      initial: board.cells,
      moveBudget: 4,
    );
  }
}

class _Params {
  _Params({
    required this.rows,
    required this.cols,
    required this.villages,
    required this.scramble,
    required this.slack,
    required this.regionFill,
  });

  final int rows;
  final int cols;
  final int villages;
  final int scramble;
  final int slack;
  final double regionFill;
}
