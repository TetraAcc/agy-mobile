import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../network/api_client.dart';
import 'l10n_ext.dart';

/// Maps known [ApiException] error codes, HTTP status codes, and [DioException]
/// network errors to localized user-facing messages.
String localizeError(BuildContext context, Object error) =>
    localizeErrorWithL10n(context.l10n, error);

String localizeErrorWithL10n(AppLocalizations l10n, Object error) {
  if (error is UnauthorizedException) {
    return l10n.errUnauthorized;
  }
  if (error is BinaryFileApiException) {
    return l10n.errBinaryFile;
  }
  if (error is ApiException) {
    final code = (error.errorCode ?? '').trim().toLowerCase();
    switch (code) {
      case 'unauthorized':
      case 'token_expired':
      case 'invalid_token':
        return l10n.errUnauthorized;
      case 'forbidden':
      case 'read_only':
      case 'permission_denied':
        return l10n.errForbidden;
      case 'not_found':
        return l10n.errNotFound;
      case 'binary_file':
        return l10n.errBinaryFile;
      case 'node_offline':
      case 'agent_offline':
        return l10n.errNodeOffline;
      case 'timeout':
        return l10n.errTimeout;
    }
    switch (error.statusCode) {
      case 401:
        return l10n.errUnauthorized;
      case 403:
        return l10n.errForbidden;
      case 404:
        return l10n.errNotFound;
      case 415:
        return l10n.errBinaryFile;
      case 502:
      case 503:
      case 504:
        return l10n.errNodeOffline;
    }
    if (error.message.trim().isNotEmpty) {
      return error.message.trim();
    }
    return l10n.errUnknown;
  }
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return l10n.errTimeout;
      case DioExceptionType.connectionError:
        return l10n.errNetwork;
      default:
        break;
    }
  }
  final text = error.toString().replaceFirst('Exception: ', '').trim();
  if (text.isEmpty) return l10n.errUnknown;
  final lower = text.toLowerCase();
  if (lower.contains('timed out') || lower.contains('timeout')) {
    return l10n.errTimeout;
  }
  if (lower.contains('socketexception') || lower.contains('connection refused')) {
    return l10n.errNetwork;
  }
  return text;
}
