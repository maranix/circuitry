import 'dart:async';

/// Current network reachability state observed by the sync engine.
enum ConnectivityStatus { online, offline }

/// Wave 0 service broadcasting network reachability changes.
final class ConnectivityMonitor {
  /// Creates a monitor starting at [initialStatus].
  new({ConnectivityStatus initialStatus = .offline}) : _current = initialStatus;

  final StreamController<ConnectivityStatus> _controller = .broadcast();
  ConnectivityStatus _current;
  bool _isClosed = false;

  /// The most recently reported connectivity status.
  ConnectivityStatus get current => _current;

  /// Stream of connectivity transitions.
  Stream<ConnectivityStatus> get status => _controller.stream;

  /// Whether the underlying broadcast stream controller has been closed.
  bool get isClosed => _isClosed;

  /// Whether at least one listener is currently subscribed to [status].
  bool get hasListeners => _controller.hasListener;

  /// Transitions to [next] and broadcasts the change if active and distinct.
  void setStatus(ConnectivityStatus next) {
    if (_isClosed || _current == next) return;
    _current = next;
    _controller.add(next);
  }

  /// Flips between [ConnectivityStatus.online] and [ConnectivityStatus.offline].
  void toggle() => setStatus(_current == .online ? .offline : .online);

  /// Idempotently closes the underlying stream controller.
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await _controller.close();
  }
}
