/// Holds ICE candidates until the other side is able to take them: before the
/// session description has been sent (outgoing) or applied (incoming).
class IceCandidateGate<T> {
  IceCandidateGate(this._deliver);

  final void Function(T candidate) _deliver;
  final _held = <T>[];
  bool _open = false;

  void add(T candidate) => _open ? _deliver(candidate) : _held.add(candidate);

  void open() {
    if (_open) return;
    _open = true;
    _held.forEach(_deliver);
    _held.clear();
  }
}
