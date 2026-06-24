import 'package:shared_preferences/shared_preferences.dart';

import '../game/levels.dart';

/// Persists which levels are unlocked / completed.
class Progress {
  Progress._(this._prefs);

  final SharedPreferences _prefs;

  static const _kUnlocked = 'unlocked_levels';
  static const _kCompleted = 'completed_levels';

  static Future<Progress> load() async {
    final prefs = await SharedPreferences.getInstance();
    return Progress._(prefs);
  }

  /// Highest unlocked level number (1-based). At least 1.
  int get unlocked {
    final v = _prefs.getInt(_kUnlocked) ?? 1;
    return v.clamp(1, LevelFactory.count);
  }

  Set<int> get completed {
    final list = _prefs.getStringList(_kCompleted) ?? const [];
    return list.map(int.parse).toSet();
  }

  bool isUnlocked(int number) => number <= unlocked;
  bool isCompleted(int number) => completed.contains(number);

  Future<void> markCompleted(int number) async {
    final done = completed..add(number);
    await _prefs.setStringList(
      _kCompleted,
      done.map((e) => e.toString()).toList(),
    );
    final next = number + 1;
    if (next <= LevelFactory.count && next > unlocked) {
      await _prefs.setInt(_kUnlocked, next);
    }
  }

  int get completedCount => completed.length;
}
