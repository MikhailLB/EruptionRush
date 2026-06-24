/// Type of a single tile on the tectonic board.
enum Cell {
  empty, // a gap in the crust, lava cannot pass
  plate, // a movable neutral plate, conducts lava
  source, // the volcano vent, origin of the lava
  crater, // the safe crater, lava MUST reach here
  village, // inhabited land, lava must NOT reach here
  barrier, // solid rune wall, blocks lava
}

extension CellInfo on Cell {
  /// Whether lava can flow through / into this tile.
  bool get conducts =>
      this == Cell.plate ||
      this == Cell.source ||
      this == Cell.crater ||
      this == Cell.village;
}

/// The live, mutable state of a puzzle board.
///
/// The whole board is made of tectonic plates that slide cyclically: rotating
/// a row or a column wraps the tiles around (toroidal shift). This guarantees
/// that any scrambled board can be solved by replaying the inverse shifts.
class Board {
  Board(this.rows, this.cols, this.cells)
      : assert(cells.length == rows * cols);

  final int rows;
  final int cols;
  final List<Cell> cells;

  int index(int r, int c) => r * cols + c;
  Cell at(int r, int c) => cells[index(r, c)];

  Board clone() => Board(rows, cols, List<Cell>.from(cells));

  bool equalsState(Board other) {
    if (rows != other.rows || cols != other.cols) return false;
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] != other.cells[i]) return false;
    }
    return true;
  }

  // --- Tectonic shifts (cyclic) ---

  void rotateRowLeft(int r) {
    final first = cells[index(r, 0)];
    for (var c = 0; c < cols - 1; c++) {
      cells[index(r, c)] = cells[index(r, c + 1)];
    }
    cells[index(r, cols - 1)] = first;
  }

  void rotateRowRight(int r) {
    final last = cells[index(r, cols - 1)];
    for (var c = cols - 1; c > 0; c--) {
      cells[index(r, c)] = cells[index(r, c - 1)];
    }
    cells[index(r, 0)] = last;
  }

  void rotateColUp(int c) {
    final first = cells[index(0, c)];
    for (var r = 0; r < rows - 1; r++) {
      cells[index(r, c)] = cells[index(r + 1, c)];
    }
    cells[index(rows - 1, c)] = first;
  }

  void rotateColDown(int c) {
    final last = cells[index(rows - 1, c)];
    for (var r = rows - 1; r > 0; r--) {
      cells[index(r, c)] = cells[index(r - 1, c)];
    }
    cells[index(0, c)] = last;
  }

  // --- Lava simulation ---

  /// Flood-fills lava from every source over 4-connected conductive tiles.
  /// Returns the set of reached cell indices.
  Set<int> floodReached() {
    final reached = <int>{};
    final stack = <int>[];
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] == Cell.source) {
        reached.add(i);
        stack.add(i);
      }
    }
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final r = i ~/ cols;
      final c = i % cols;
      for (final n in _neighbors(r, c)) {
        if (!reached.contains(n) && cells[n].conducts) {
          reached.add(n);
          stack.add(n);
        }
      }
    }
    return reached;
  }

  Iterable<int> _neighbors(int r, int c) sync* {
    if (r > 0) yield index(r - 1, c);
    if (r < rows - 1) yield index(r + 1, c);
    if (c > 0) yield index(r, c - 1);
    if (c < cols - 1) yield index(r, c + 1);
  }

  /// True when lava reaches every crater and no village.
  bool isSolved() {
    final reached = floodReached();
    var hasCrater = false;
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      if (cell == Cell.crater) {
        hasCrater = true;
        if (!reached.contains(i)) return false;
      } else if (cell == Cell.village && reached.contains(i)) {
        return false;
      }
    }
    return hasCrater;
  }
}

/// A generated, ready-to-play puzzle definition.
class Level {
  Level({
    required this.number,
    required this.rows,
    required this.cols,
    required this.initial,
    required this.moveBudget,
  });

  final int number; // 1-based
  final int rows;
  final int cols;
  final List<Cell> initial;
  final int moveBudget;

  Board freshBoard() => Board(rows, cols, List<Cell>.from(initial));
}
