/// Back/forward stacks of visited shell sections.
///
/// A new navigation records the section left and clears the forward stack;
/// going back moves the current section to the forward stack and vice versa.
class ShellNavigationHistory {
  /// Most sections kept for going back.
  static const maxEntries = 20;

  final List<int> _back = [];
  final List<int> _forward = [];

  bool get canGoBack => _back.isNotEmpty;
  bool get canGoForward => _forward.isNotEmpty;

  /// Records a user navigation away from [from].
  void record(int from) {
    _back.add(from);
    if (_back.length > maxEntries) _back.removeAt(0);
    _forward.clear();
  }

  /// Forgets everything (navigating home).
  void clear() {
    _back.clear();
    _forward.clear();
  }

  /// Section to go back to from [current], or null when there is none.
  int? goBack(int current) {
    if (_back.isEmpty) return null;
    _forward.add(current);
    return _back.removeLast();
  }

  /// Section to go forward to from [current], or null when there is none.
  int? goForward(int current) {
    if (_forward.isEmpty) return null;
    _back.add(current);
    return _forward.removeLast();
  }
}
