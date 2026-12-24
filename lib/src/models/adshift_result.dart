import 'adshift_error.dart';

/// What the SDK knew about the API key when `start()` answered.
///
/// `start()` does not wait for the server, so the status is usually
/// [pending], and [valid] when the key was accepted within the last day.
enum AdshiftApiKeyValidationStatus {
  /// Not checked yet; needs no action.
  pending,

  /// The key was accepted.
  valid,

  /// The key was rejected; no data is reported.
  invalid,
}

/// The answer of `Adshift.instance.start()`.
///
/// [success] says whether the SDK started on the device, not whether the
/// server accepted the API key. A rejected key is reported to
/// `AdshiftConfig.onError` as `INVALID_API_KEY` once the server has answered,
/// on both platforms; it is [AdshiftApiKeyValidationStatus.invalid] here only
/// when the SDK knew it already.
final class AdshiftStartResult {
  /// The SDK started.
  const AdshiftStartResult.success({this.apiKeyValidationStatus})
    : error = null;

  /// The SDK did not start because of [error].
  const AdshiftStartResult.failure(
    AdshiftError this.error, {
    this.apiKeyValidationStatus,
  });

  /// The API key check, when the platform stated it.
  final AdshiftApiKeyValidationStatus? apiKeyValidationStatus;

  /// Why the SDK did not start; null on success.
  final AdshiftError? error;

  /// Whether the SDK started.
  bool get success => error == null;

  @override
  String toString() => success
      ? 'AdshiftStartResult.success(${apiKeyValidationStatus?.name ?? ''})'
      : 'AdshiftStartResult.failure($error)';
}

/// The answer of `trackEvent()`, `trackPurchase()` and `logAdRevenue()`.
///
/// Success means the SDK accepted the call, not that the data was delivered
/// yet.
final class AdshiftResult {
  /// The call was accepted.
  const AdshiftResult.success() : error = null;

  /// The call was declined because of [error].
  const AdshiftResult.failure(AdshiftError this.error);

  /// Why the call was declined; null on success.
  final AdshiftError? error;

  /// Whether the call was accepted.
  bool get success => error == null;

  @override
  String toString() =>
      success ? 'AdshiftResult.success()' : 'AdshiftResult.failure($error)';
}
