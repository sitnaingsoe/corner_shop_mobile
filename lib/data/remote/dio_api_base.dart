import 'package:dio/dio.dart';

import '../../domain/errors/pos_failure.dart';

/// Shared HTTP transport for separate API clients (POS, Auth, Platform Admin).
class DioApiBase {
  DioApiBase({required String baseUrl, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: normalizeBaseUrl(baseUrl),
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 15),
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              validateStatus: (status) => status != null && status < 500,
            ),
          );

  final Dio _dio;

  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  void updateBaseUrl(String baseUrl) {
    _dio.options.baseUrl = normalizeBaseUrl(baseUrl);
  }

  Options _options({
    String? token,
    String? tenantId,
    String? counterId,
    String? idempotencyKey,
  }) {
    return Options(
      headers: {
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (tenantId != null && tenantId.isNotEmpty) 'x-tenant-id': tenantId,
        if (counterId != null && counterId.isNotEmpty) 'x-branch-id': counterId,
        if (idempotencyKey != null && idempotencyKey.isNotEmpty)
          'Idempotency-Key': idempotencyKey,
      },
    );
  }

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    String? token,
    String? tenantId,
    String? counterId,
    String? idempotencyKey,
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    late Response<dynamic> response;
    try {
      final options = _options(
        token: token,
        tenantId: tenantId,
        counterId: counterId,
        idempotencyKey: idempotencyKey,
      );
      switch (method) {
        case 'GET':
          response = await _dio.get<dynamic>(
            path,
            queryParameters: query,
            options: options,
          );
        case 'POST':
          response = await _dio.post<dynamic>(
            path,
            data: body,
            queryParameters: query,
            options: options,
          );
        case 'PATCH':
          response = await _dio.patch<dynamic>(
            path,
            data: body,
            queryParameters: query,
            options: options,
          );
        case 'DELETE':
          response = await _dio.delete<dynamic>(
            path,
            data: body,
            queryParameters: query,
            options: options,
          );
        default:
          throw PosException('Unsupported HTTP method: $method');
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.badResponse && e.response != null) {
        response = e.response!;
      } else if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError) {
        throw const PosException(
          'ဆာဗာသို့ ချိတ်ဆက်၍ မရပါ။ Server URL နှင့် Network ကို စစ်ဆေးပါ။',
          code: 'NETWORK_ERROR',
        );
      } else {
        throw const PosException(
          'ဆာဗာနှင့် ဆက်သွယ်ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
          code: 'NETWORK_ERROR',
        );
      }
    } catch (e) {
      if (e is PosException) rethrow;
      throw const PosException('ဆာဗာနှင့် ဆက်သွယ်ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။');
    }

    final raw = response.data;
    if (raw is! Map<String, dynamic>) {
      throw PosException(
        'ဆာဗာမှ ပြန်ကြားချက် ဖတ်၍မရပါ (${response.statusCode}).',
      );
    }

    if (raw['ok'] != true) {
      final err = raw['error'] as Map<String, dynamic>?;
      final rawCode = err?['code'] as String?;
      final code =
          rawCode ?? (response.statusCode == 409 ? 'DUPLICATE_SALE' : null);
      final serverMessage =
          err?['message'] as String? ??
          'Request failed (${response.statusCode}).';
      throw PosException(_localizeError(code, serverMessage), code: code);
    }

    return (raw['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  String _localizeError(String? code, String fallback) {
    switch (code) {
      case 'UNAUTHORIZED':
        return 'အကောင့်ဝင်ရောက်မှု သက်တမ်းကုန်ဆုံးသွားပါပြီ သို့မဟုတ် မှားယွင်းနေပါသည်။';
      case 'INSUFFICIENT_STOCK':
        return 'လက်ကျန် Stock မလုံလောက်ပါ။';
      case 'SUBSCRIPTION_INACTIVE':
        return 'ဆိုင်၏ Subscription သက်တမ်းကုန်ဆုံးနေပါသည်။';
      case 'LICENSE_EXPIRED':
        return 'ဆိုင်၏ License သက်တမ်းကုန်ဆုံးနေပါသည်။ Platform Admin ကို ဆက်သွယ်ပါ။';
      case 'TENANT_SUSPENDED':
        return 'ဆိုင်အကောင့် ယာယီပိတ်ထားပါသည်။';
      case 'BRANCH_ACCESS_DENIED':
        return 'ဤကောင်တာသို့ ဝင်ရောက်ခွင့် မရှိပါ။';
      case 'DUPLICATE_SKU':
        return 'ဤ SKU ဖြင့် ပစ္စည်းရှိပြီးသား ဖြစ်နေပါသည်။';
      case 'DUPLICATE_BARCODE':
        return 'ဤ ဘားကုဒ်ဖြင့် ပစ္စည်းရှိပြီးသား ဖြစ်နေပါသည်။';
      case 'DUPLICATE_SALE':
      case 'DUPLICATE_IDEMPOTENCY_KEY':
      case 'IDEMPOTENCY_CONFLICT':
        return 'ဤဘောင်ချာ UUID ဖြင့် Server တွင် မှတ်တမ်းတင်ပြီးသား ဖြစ်နေပါသည်။';
      case 'CREDIT_LIMIT_EXCEEDED':
        return 'ဝယ်သူ၏ အကြွေးကန့်သတ်ချက် ကျော်လွန်နေပါသည်။';
      default:
        return fallback;
    }
  }
}
