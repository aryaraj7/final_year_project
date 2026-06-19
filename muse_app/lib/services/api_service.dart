import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  // Change this to your backend server address.
  // For Android emulator: http://10.0.2.2:5001
  // For physical Android phone: your Mac's local IP (e.g. http://192.168.137.215:5001)
  // For iOS simulator: http://127.0.0.1:5001
  // For physical iPhone: your Mac's local IP (e.g. http://192.168.1.5:5001)
  static const String baseUrl = 'http://192.168.1.5:5001/api';

  static String? _token;

  static void setToken(String token) => _token = token;
  static void clearToken() => _token = null;

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  // ---------- AUTH ----------

  static Future<Map<String, dynamic>> login(
      String email, String password) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl/auth/login'),
          headers: _headers,
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(const Duration(seconds: 15));
    return _handle(response);
  }

  static Future<Map<String, dynamic>> changePassword(
      String currentPassword, String newPassword) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl/auth/change-password'),
          headers: _headers,
          body: jsonEncode({
            'current_password': currentPassword,
            'new_password': newPassword,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _handle(response);
  }

  // ---------- MANAGER – Users ----------

  static Future<Map<String, dynamic>> getUsers() async {
    final r = await http
        .get(Uri.parse('$baseUrl/manager/users'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> createUser(
      Map<String, dynamic> data) async {
    final r = await http
        .post(Uri.parse('$baseUrl/manager/users'),
            headers: _headers, body: jsonEncode(data))
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> toggleUser(
      String userId, bool isActive) async {
    final r = await http
        .patch(Uri.parse('$baseUrl/manager/users/$userId'),
            headers: _headers,
            body: jsonEncode({'is_active': isActive}))
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  // ---------- MANAGER – Subjects ----------

  static Future<Map<String, dynamic>> getSubjects() async {
    final r = await http
        .get(Uri.parse('$baseUrl/manager/subjects'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> createSubject(
      Map<String, dynamic> data) async {
    final r = await http
        .post(Uri.parse('$baseUrl/manager/subjects'),
            headers: _headers, body: jsonEncode(data))
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  // ---------- MANAGER – Scripts ----------

  static Future<Map<String, dynamic>> getUnassignedScripts() async {
    final r = await http
        .get(Uri.parse('$baseUrl/manager/scripts/unassigned'),
            headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> getAllScripts() async {
    final r = await http
        .get(Uri.parse('$baseUrl/manager/scripts'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> allocateScripts(
      List<String> scriptIds, String evaluatorId) async {
    final r = await http
        .post(Uri.parse('$baseUrl/manager/allocate'),
            headers: _headers,
            body: jsonEncode(
                {'script_ids': scriptIds, 'evaluator_id': evaluatorId}))
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  // ---------- MANAGER – Results ----------

  static Future<Map<String, dynamic>> getDashboardStats() async {
    final r = await http
        .get(Uri.parse('$baseUrl/manager/stats'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<List<int>> downloadResults(String subjectCode) async {
    final r = await http
        .get(
          Uri.parse('$baseUrl/manager/results?subject_code=$subjectCode'),
          headers: {
            if (_token != null) 'Authorization': 'Bearer $_token',
          },
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode == 200) return r.bodyBytes;
    throw ApiException('Failed to download results', statusCode: r.statusCode);
  }

  // ---------- SCANNER ----------

  static Future<Map<String, dynamic>> getUploadStats() async {
    final r = await http
        .get(Uri.parse('$baseUrl/scanner/stats'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> saveAnswerKey(
      String subjectCode, List<Map<String, dynamic>> answerKey) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/scanner/answer-key'),
          headers: _headers,
          body: jsonEncode({
            'subject_code': subjectCode,
            'answer_key': answerKey,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> uploadScript({
    required File pdfFile,
    required String subjectCode,
    required String barcodeId,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/scanner/upload'),
    );
    if (_token != null) {
      request.headers['Authorization'] = 'Bearer $_token';
    }
    request.fields['subject_code'] = subjectCode;
    request.fields['barcode_id'] = barcodeId;
    request.files.add(await http.MultipartFile.fromPath(
      'file',
      pdfFile.path,
    ));

    final streamed = await request.send().timeout(const Duration(seconds: 60));
    final response = await http.Response.fromStream(streamed);
    return _handle(response);
  }

  // ---------- EVALUATOR ----------

  static Future<Map<String, dynamic>> getAssignedScripts() async {
    final r = await http
        .get(Uri.parse('$baseUrl/evaluator/scripts'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> submitMarks(
      String scriptId, List<Map<String, dynamic>> questionMarks) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/evaluator/submit/$scriptId'),
          headers: _headers,
          body: jsonEncode({'question_marks': questionMarks}),
        )
        .timeout(const Duration(seconds: 15));
    return _handle(r);
  }

  static String getPdfViewUrl(String maskingId) =>
      '$baseUrl/evaluator/script-pdf/$maskingId?token=$_token';

  // ---------- Internal ----------

  static Map<String, dynamic> _handle(http.Response response) {
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    throw ApiException(
      body['message'] as String? ?? 'Request failed',
      statusCode: response.statusCode,
    );
  }
}
