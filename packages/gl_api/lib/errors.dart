/// The server answered with an error (ProblemDetails body when it has one).
class ApiError implements Exception {
  const ApiError(this.status, {this.title, this.detail, this.code, this.errors = const {}});

  factory ApiError.fromBody(int status, Object? body) {
    if (body is! Map) return ApiError(status);
    final errors = <String, List<String>>{
      for (final e in (body['errors'] as Map? ?? const {}).entries)
        e.key as String: (e.value as List<dynamic>).map((m) => m.toString()).toList(),
    };
    return ApiError(status, title: body['title'] as String?, detail: body['detail'] as String?, code: body['code'] as String?, errors: errors);
  }

  final int status;
  final String? title;
  final String? detail;
  /// The machine-readable case of a 409 the client can branch on (e.g. `pendingOrders`).
  final String? code;
  /// Field name → messages, for 422 validation problems.
  final Map<String, List<String>> errors;

  /// The most specific message the server gave, if any.
  String? get message => detail ?? (errors.isNotEmpty ? errors.values.first.first : title);

  @override
  String toString() => 'ApiError($status, ${message ?? '-'})';
}

/// The refresh token was rejected: the user must log in again.
class SessionExpired implements Exception {
  const SessionExpired();
  @override
  String toString() => 'SessionExpired';
}

/// No answer from the server (offline, refused, timed out).
class ApiUnreachable implements Exception {
  const ApiUnreachable(this.cause);
  final Object? cause;
  @override
  String toString() => 'ApiUnreachable($cause)';
}
