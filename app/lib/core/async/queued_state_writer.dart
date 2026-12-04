/// Stages state edits in acceptance order without waiting for earlier saves.
///
/// Each write retains its persistence operation independently of its UI owner.
/// Save failures propagate to that caller without blocking subsequent writes;
/// the staged value stays optimistic until the owner reloads it.
final class QueuedStateWriter<T> {
  QueuedStateWriter({required this._onChanged});

  final void Function(T value) _onChanged;
  late Future<T> _value;
  Future<void> _saveTail = Future<void>.value();
  int _generation = 0;

  /// Rebases UI state while retaining all accepted persistence operations.
  Future<T> load(Future<T> initialValue) async {
    _generation++;
    _value = initialValue;
    await initialValue;
    return _value;
  }

  Future<void> write(
    T Function(T value) update, {
    required Future<void> Function() persist,
  }) {
    final int generation = _generation;
    final Future<T> next = _value.then(update);
    _value = next;
    final Future<void> published = next.then((value) {
      if (generation == _generation) {
        _onChanged(value);
      }
    });
    final Future<void> saved = Future.wait<void>([_saveTail, published])
        .then((_) => persist());
    _saveTail = saved.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return saved;
  }
}
