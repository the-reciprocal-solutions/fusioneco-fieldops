import '../network/api_exception.dart';

/// The server's refusal text (plain words, already written for people), or [fallback] when it never answered.
String siteErrorText(Object e, String fallback) {
  if (e is HttpFailure && e.message.isNotEmpty) return e.message;
  return fallback;
}

/// `{ fieldKey: message }` from a 400 that carries `fieldErrors` (a custom field the server refused); empty otherwise.
Map<String, String> siteFieldErrors(Object e) {
  if (e is! HttpFailure) return const {};
  final body = e.body;
  final fe = body is Map ? body['fieldErrors'] : null;
  if (fe is! Map) return const {};
  return {for (final x in fe.entries) '${x.key}': '${x.value}'};
}
