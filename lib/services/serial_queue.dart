class SerialQueue {
  Future<void> _tail = Future.value();
  void enqueue(Future<void> Function() task) {
    _tail = _tail.then((_) => task()).catchError((_) {});
  }
}

