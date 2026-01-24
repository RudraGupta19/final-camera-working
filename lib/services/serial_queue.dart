import 'dart:async';

class SerialQueue {
  Future<void> _tail = Future.value();
  void enqueue(Future<void> Function() task) {
    _tail = _tail.then((_) => task()).catchError((_) {});
  }
  Future<T> enqueueResult<T>(Future<T> Function() task) {
    final c = Completer<T>();
    _tail = _tail.then((_) => task()).then((v) {
      if (!c.isCompleted) c.complete(v);
    }).catchError((e, st) {
      if (!c.isCompleted) c.completeError(e, st);
    }).whenComplete(() {});
    return c.future;
  }
}
