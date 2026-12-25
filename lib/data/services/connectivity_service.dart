import 'dart:async';

/// The device's online/offline signal.
///
/// A deliberately tiny surface: a value and a stream. In the running app
/// main() connects it to `connectivity_plus` through `feedConnectivity`; the
/// tests flip it directly to drive the offline and reconnect paths. Keeping
/// the plugin out of this class is what makes those paths testable with no
/// platform channel.
class ConnectivityService {
  /// Creates the signal, [online] by default.
  ConnectivityService({bool online = true}) : _online = online;

  bool _online;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  /// Whether the device currently has connectivity.
  bool get isOnline => _online;

  /// Emits whenever connectivity flips, with the new value.
  Stream<bool> get onStatusChange => _controller.stream;

  /// Flips connectivity and notifies listeners, ignoring no-op changes.
  set isOnline(bool value) {
    if (value == _online) return;
    _online = value;
    _controller.add(value);
  }

  /// Closes the status stream. Called when the owning provider disposes.
  void dispose() => unawaited(_controller.close());
}
