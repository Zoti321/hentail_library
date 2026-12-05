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
    final Future<T> next = _applyUpdate(_value, update);
    _value = next;
    final Future<void> published = _publish(next, generation);
    final Future<void> saved = _persistAfter(_saveTail, published, persist);
    _saveTail = _ignoreFailure(saved);
    return saved;
  }

  Future<T> _applyUpdate(Future<T> value, T Function(T value) update) async {
    return update(await value);
  }

  Future<void> _publish(Future<T> next, int generation) async {
    final T value = await next;
    if (generation == _generation) _onChanged(value);
  }

  Future<void> _persistAfter(
    Future<void> previousSave,
    Future<void> published,
    Future<void> Function() persist,
  ) async {
    await Future.wait<void>([previousSave, published]);
    await persist();
  }

  Future<void> _ignoreFailure(Future<void> future) async {
    try {
      await future;
    } on Object {
      // A failed save must not block later accepted writes.
    }
  }
}
