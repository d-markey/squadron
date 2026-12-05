/// Base interface for cancellation token managers.
abstract class CancelationTokenManager {
  int get maxParallel;

  void dispose();
}
