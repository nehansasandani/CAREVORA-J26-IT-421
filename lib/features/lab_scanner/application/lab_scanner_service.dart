import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../domain/lab_scan_models.dart';

class LabScannerApiException implements Exception {
  final String message;
  final int? statusCode;

  const LabScannerApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Dedicated HTTP client for the independent Lab Report Scanner backend endpoints.
class LabScannerService {
  static String get baseUrl => AppConfig.backendBaseUrl;

  static Map<String, String> _headers(String? token, {bool json = true}) {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Map<String, dynamic>? _decodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  /// Fetch residents list independently from `/api/residents`.
  static Future<List<LabResidentOption>> fetchResidents({String? token}) async {
    final uri = Uri.parse('$baseUrl/api/residents');
    try {
      final res = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 10));
      final decoded = _decodeMap(res.body);
      final dynamic listRaw = decoded != null ? decoded['data'] : jsonDecode(res.body);
      if (res.statusCode == 200 && listRaw is List) {
        return listRaw
            .whereType<Map>()
            .map((e) => LabResidentOption.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Upload a lab report photo (JPG/PNG/WEBP) or PDF for OCR biomarker extraction.
  static Future<LabOcrExtractResult> extractFromBytes({
    required Uint8List bytes,
    required String filename,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/ocr-extract');
    final request = http.MultipartRequest('POST', uri);
    request.headers.addAll(_headers(token, json: false));
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));

    http.StreamedResponse streamed;
    try {
      streamed = await request.send().timeout(const Duration(seconds: 45));
    } catch (e) {
      throw LabScannerApiException('Unable to reach Carevora server for OCR extraction: $e');
    }

    final body = await streamed.stream.bytesToString();
    final decoded = _decodeMap(body);
    if (streamed.statusCode == 200 && decoded?['success'] == true && decoded?['data'] is Map) {
      return LabOcrExtractResult.fromJson((decoded!['data'] as Map).cast<String, dynamic>());
    }
    throw LabScannerApiException(
      decoded?['message']?.toString() ?? 'Lab OCR extraction failed (HTTP ${streamed.statusCode}).',
      statusCode: streamed.statusCode,
    );
  }

  /// Parse raw/pasted lab report text into structured biomarkers.
  static Future<LabOcrExtractResult> parseRawText({
    required String rawText,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/parse-text');
    http.Response res;
    try {
      res = await http
          .post(uri, headers: _headers(token), body: jsonEncode({'raw_text': rawText}))
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      throw LabScannerApiException('Unable to reach Carevora server to parse lab text: $e');
    }
    final decoded = _decodeMap(res.body);
    if (res.statusCode == 200 && decoded?['success'] == true && decoded?['data'] is Map) {
      return LabOcrExtractResult.fromJson((decoded!['data'] as Map).cast<String, dynamic>());
    }
    throw LabScannerApiException(
      decoded?['message']?.toString() ?? 'Lab text parsing failed (HTTP ${res.statusCode}).',
      statusCode: res.statusCode,
    );
  }

  /// Fetch built-in Sri Lankan sample lab reports for quick testing/demonstration.
  static Future<List<LabSampleReport>> fetchSamples({String? token}) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/samples');
    try {
      final res = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 10));
      final decoded = _decodeMap(res.body);
      final data = decoded?['data'] is Map ? (decoded!['data'] as Map).cast<String, dynamic>() : null;
      final list = data?['samples'];
      if (res.statusCode == 200 && list is List) {
        return list
            .whereType<Map>()
            .map((e) => LabSampleReport.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Run Hybrid Clinical Guidelines + ML Ensemble risk evaluation and persist to DB.
  static Future<LabScanReportRecord> analyzeAndSave({
    required int residentId,
    required Map<String, double> biomarkers,
    double? age,
    String? sex,
    String? sourceFileName,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/residents/$residentId/analyze');
    final payload = <String, dynamic>{
      'biomarkers': biomarkers,
    };
    if (age != null) payload['age'] = age;
    if (sex != null && sex.isNotEmpty) payload['sex'] = sex;
    if (sourceFileName != null && sourceFileName.isNotEmpty) {
      payload['sourceFileName'] = sourceFileName;
    }

    http.Response res;
    try {
      res = await http
          .post(uri, headers: _headers(token), body: jsonEncode(payload))
          .timeout(const Duration(seconds: 25));
    } catch (e) {
      throw LabScannerApiException('Unable to connect to Carevora server for lab risk analysis: $e');
    }

    final decoded = _decodeMap(res.body);
    if (res.statusCode == 200 && decoded?['success'] == true && decoded?['data'] is Map) {
      return LabScanReportRecord.fromJson((decoded!['data'] as Map).cast<String, dynamic>());
    }
    throw LabScannerApiException(
      decoded?['message']?.toString() ?? 'Lab risk analysis failed (HTTP ${res.statusCode}).',
      statusCode: res.statusCode,
    );
  }

  /// Fetch a resident's complete Lab Report Scanner history (newest first).
  static Future<List<LabScanReportRecord>> fetchResidentHistory({
    required int residentId,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/residents/$residentId/history');
    try {
      final res = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 10));
      final decoded = _decodeMap(res.body);
      if (res.statusCode == 200 && decoded?['data'] is List) {
        return (decoded!['data'] as List)
            .whereType<Map>()
            .map((e) => LabScanReportRecord.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Fetch a resident's most recent saved Lab Report Scanner record.
  static Future<LabScanReportRecord?> fetchResidentLatest({
    required int residentId,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/residents/$residentId/latest');
    try {
      final res = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 10));
      final decoded = _decodeMap(res.body);
      if (res.statusCode == 200 && decoded?['data'] is Map) {
        return LabScanReportRecord.fromJson((decoded!['data'] as Map).cast<String, dynamic>());
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Fetch facility-wide Lab Report Scanner analytics for Analytics Dashboard.
  static Future<LabFacilitySummary?> fetchFacilitySummary({String? token}) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/facility-summary');
    try {
      final res = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 12));
      final decoded = _decodeMap(res.body);
      if (res.statusCode == 200 && decoded?['data'] is Map) {
        return LabFacilitySummary.fromJson((decoded!['data'] as Map).cast<String, dynamic>());
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Delete a stored lab scan report.
  static Future<bool> deleteReport({required int reportId, String? token}) async {
    final uri = Uri.parse('$baseUrl/api/lab-scanner/reports/$reportId');
    try {
      final res = await http.delete(uri, headers: _headers(token)).timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
