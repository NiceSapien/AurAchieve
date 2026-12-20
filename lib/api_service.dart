import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:appwrite/appwrite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'main.dart';
import 'screens/email_verification.dart';

dynamic _parseJson(String jsonString) {
  return jsonDecode(jsonString);
}

class AppConfig {
  static const String defaultBaseUrl = 'https://api.aurachieve.com';
  static String baseUrl = defaultBaseUrl;

  static const String defaultAppwriteEndpoint =
      'https://sgp.cloud.appwrite.io/v1';
  static String appwriteEndpoint = defaultAppwriteEndpoint;

  static const String defaultAppwriteProjectId = '6b1f90e2001ab6647686';
  static String appwriteProjectId = defaultAppwriteProjectId;

  static const String defaultProfileBucketId = '69538a24001337545e6b';
  static String profileBucketId = defaultProfileBucketId;

  static const String defaultMemoryLanesBucketId = '69538a24001337545e6b';
  static String memoryLanesBucketId = defaultMemoryLanesBucketId;

  static const String defaultStorageProvider = 'appwrite';
  static String storageProvider = defaultStorageProvider;

  static String? mediaBaseUrl;

  static bool get useB2Storage => storageProvider.toLowerCase() == 'b2';

  static String avatarUrl(String username, {int? cacheBust}) {
    final encoded = Uri.encodeComponent(username);
    if (useB2Storage) {
      final suffix = cacheBust != null ? '?v=$cacheBust' : '';
      return '$baseUrl/api/storage/avatar/$encoded$suffix';
    }
    final suffix = cacheBust != null ? '&v=$cacheBust' : '';
    return '$appwriteEndpoint/storage/buckets/$profileBucketId/files/$encoded/view?project=$appwriteProjectId$suffix';
  }

  static void setBaseUrl(String newUrl) {
    if (newUrl.isNotEmpty &&
        (newUrl.startsWith('http://') || newUrl.startsWith('https://'))) {
      baseUrl = newUrl.endsWith('/')
          ? newUrl.substring(0, newUrl.length - 1)
          : newUrl;
    }
  }

  static void setAppwriteConfig(
    String endpoint,
    String projectId, {
    String? memoryLanesBucket,
    String? profileBucket,
  }) {
    if (endpoint.isNotEmpty) appwriteEndpoint = endpoint;
    if (projectId.isNotEmpty) appwriteProjectId = projectId;
    profileBucketId = (profileBucket != null && profileBucket.isNotEmpty)
        ? profileBucket
        : defaultProfileBucketId;
    memoryLanesBucketId =
        (memoryLanesBucket != null && memoryLanesBucket.isNotEmpty)
            ? memoryLanesBucket
            : defaultMemoryLanesBucketId;
  }

  static void setStorageConfig({
    String? provider,
    String? mediaUrl,
  }) {
    if (provider != null && provider.isNotEmpty) {
      storageProvider = provider.toLowerCase();
    }
    if (mediaUrl != null && mediaUrl.isNotEmpty) {
      mediaBaseUrl = mediaUrl.endsWith('/')
          ? mediaUrl.substring(0, mediaUrl.length - 1)
          : mediaUrl;
    } else if (mediaUrl == null || mediaUrl.isEmpty) {
      mediaBaseUrl = null;
    }
  }

  static const String _prefKey = 'api_base_url';
  static const String _prefKeyAppwriteEndpoint = 'appwrite_endpoint';
  static const String _prefKeyAppwriteProject = 'appwrite_project_id';
  static const String _prefKeyProfileBucket = 'profile_bucket_id';
  static const String _prefKeyMemoryLanesBucket = 'memory_lanes_bucket_id';
  static const String _prefKeyStorageProvider = 'storage_provider';
  static const String _prefKeyMediaBaseUrl = 'media_base_url';

  static void resetToDefault() {
    baseUrl = defaultBaseUrl;
    appwriteEndpoint = defaultAppwriteEndpoint;
    appwriteProjectId = defaultAppwriteProjectId;
    profileBucketId = defaultProfileBucketId;
    memoryLanesBucketId = defaultMemoryLanesBucketId;
    storageProvider = defaultStorageProvider;
    mediaBaseUrl = null;
  }

  static Future<bool> fetchLatestAppwriteConfig({
    Client? client,
    String? endpointUrl,
  }) async {
    final targetUrl = endpointUrl ?? baseUrl;
    if (targetUrl.isEmpty ||
        !(targetUrl.startsWith('http://') || targetUrl.startsWith('https://'))) {
      return false;
    }

    try {
      final response = await http
          .get(Uri.parse(targetUrl))
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final String? autoEndpoint = data['appwriteEndpoint'] as String?;
        final String? autoProject = data['appwriteProjectId'] as String?;
        final String? autoMemoryLanesBucket =
            data['memoryLanesBucketId'] as String?;
        final String? autoProfileBucket = data['profileBucketId'] as String?;
        final String? autoStorageProvider = data['storageProvider'] as String?;
        final String? autoMediaBaseUrl = data['mediaBaseUrl'] as String?;

        if (autoEndpoint != null &&
            autoEndpoint.isNotEmpty &&
            autoProject != null &&
            autoProject.isNotEmpty) {
          setAppwriteConfig(
            autoEndpoint,
            autoProject,
            memoryLanesBucket: autoMemoryLanesBucket,
            profileBucket: autoProfileBucket,
          );
          setStorageConfig(
            provider: autoStorageProvider,
            mediaUrl: autoMediaBaseUrl,
          );
          await saveToPrefs();
          client?.setEndpoint(appwriteEndpoint).setProject(appwriteProjectId);
          return true;
        }
      }
    } catch (e) {
      debugPrint('Failed to fetch latest Appwrite config: $e');
    }
    return false;
  }

  static Future<void> loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved != null && saved.isNotEmpty) {
      setBaseUrl(saved);
    } else {
      baseUrl = defaultBaseUrl;
    }

    final savedEndpoint = prefs.getString(_prefKeyAppwriteEndpoint);
    if (savedEndpoint != null && savedEndpoint.isNotEmpty) {
      appwriteEndpoint = savedEndpoint;
    } else {
      appwriteEndpoint = defaultAppwriteEndpoint;
    }

    final savedProject = prefs.getString(_prefKeyAppwriteProject);
    if (savedProject != null && savedProject.isNotEmpty) {
      appwriteProjectId = savedProject;
    } else {
      appwriteProjectId = defaultAppwriteProjectId;
    }

    final savedProfileBucket = prefs.getString(_prefKeyProfileBucket);
    if (savedProfileBucket != null && savedProfileBucket.isNotEmpty) {
      profileBucketId = savedProfileBucket;
    } else {
      profileBucketId = defaultProfileBucketId;
    }

    final savedMemoryLanesBucket = prefs.getString(_prefKeyMemoryLanesBucket);
    if (savedMemoryLanesBucket != null && savedMemoryLanesBucket.isNotEmpty) {
      memoryLanesBucketId = savedMemoryLanesBucket;
    } else {
      memoryLanesBucketId = defaultMemoryLanesBucketId;
    }

    final savedProvider = prefs.getString(_prefKeyStorageProvider);
    storageProvider = (savedProvider != null && savedProvider.isNotEmpty)
        ? savedProvider
        : defaultStorageProvider;

    final savedMediaUrl = prefs.getString(_prefKeyMediaBaseUrl);
    mediaBaseUrl = (savedMediaUrl != null && savedMediaUrl.isNotEmpty)
        ? savedMediaUrl
        : null;
  }

  static Future<void> saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, baseUrl);
    await prefs.setString(_prefKeyAppwriteEndpoint, appwriteEndpoint);
    await prefs.setString(_prefKeyAppwriteProject, appwriteProjectId);
    await prefs.setString(_prefKeyProfileBucket, profileBucketId);
    await prefs.setString(_prefKeyMemoryLanesBucket, memoryLanesBucketId);
    await prefs.setString(_prefKeyStorageProvider, storageProvider);
    if (mediaBaseUrl != null && mediaBaseUrl!.isNotEmpty) {
      await prefs.setString(_prefKeyMediaBaseUrl, mediaBaseUrl!);
    } else {
      await prefs.remove(_prefKeyMediaBaseUrl);
    }
  }
}

class ApiService {
  final Account account;
  late final Storage storage;
  final _storage = const FlutterSecureStorage();

  ApiService({required this.account}) {
    storage = Storage(account.client);
  }

  Future<String?> getJwtToken({bool forceRefresh = false}) async {
    if (forceRefresh) {
      try {
        final jwt = await account.createJWT();
        await _storage.write(key: 'jwt_token', value: jwt.jwt);
        return jwt.jwt;
      } catch (e) {
        print("Failed to refresh JWT: $e");
        await _storage.delete(key: 'jwt_token');
        return null;
      }
    }
    return await _storage.read(key: 'jwt_token');
  }

  Future<http.Response> _performRequest(
    String method,
    String endpoint, {
    Object? body,
    int retryCount = 0,
    String? overrideUrl,
  }) async {
    final url = overrideUrl != null
        ? Uri.parse(overrideUrl)
        : Uri.parse('${AppConfig.baseUrl}$endpoint');
    final headers = await _getHeaders();

    http.Response response;
    switch (method) {
      case 'GET':
        response = await http.get(url, headers: headers);
        break;
      case 'POST':
        response = await http.post(url, headers: headers, body: body);
        break;
      case 'PUT':
        response = await http.put(url, headers: headers, body: body);
        break;
      case 'DELETE':
        response = await http.delete(url, headers: headers, body: body);
        break;
      case 'PATCH':
        response = await http.patch(url, headers: headers, body: body);
        break;
      default:
        throw Exception('Unsupported method: $method');
    }

    if ((response.statusCode == 401 ||
            response.body.contains("Invalid or Expired token")) &&
        retryCount == 0) {
      await getJwtToken(forceRefresh: true);
      return _performRequest(
        method,
        endpoint,
        body: body,
        retryCount: retryCount + 1,
        overrideUrl: overrideUrl,
      );
    }

    if (response.statusCode == 403) {
      final context = navigatorKey.currentContext;
      if (context != null) {
        EmailVerificationScreen.show(context, account);
      }
      throw Exception('Forbidden: Email not verified.');
    }

    return response;
  }

  List<dynamic> _asList(dynamic v) {
    if (v is List) return v;
    if (v is Map) {
      final inner = v['data'] ?? v['items'] ?? v['documents'] ?? v['list'];
      if (inner is List) return inner;
      if (inner is String) {
        try {
          final decoded = jsonDecode(inner);
          if (decoded is List) return decoded;
        } catch (_) {}
      }
    }
    if (v is String) {
      try {
        final decoded = jsonDecode(v);
        if (decoded is List) return decoded;
        if (decoded is Map) {
          final inner =
              decoded['data'] ??
              decoded['items'] ??
              decoded['documents'] ??
              decoded['list'];
          if (inner is List) return inner;
        }
      } catch (_) {}
    }
    return const [];
  }

  Future<Map<String, dynamic>> getUserProfile() async {
    final response = await _performRequest('GET', '/api/user/profile');

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load profile');
    }
  }

  static const List<String> reservedUsernames = [
    'privacy',
    'index',
    'terms',
    'help',
    'support',
    'admin',
    'root',
    'api',
    'dashboard',
    'login',
    'register',
    'auth',
    'nicesapien',
  ];

  bool isUsernameReserved(String username) {
    return reservedUsernames.contains(username.toLowerCase());
  }

  String _guessContentType(String fileId) {
    final lower = fileId.toLowerCase();
    if (lower.endsWith('.avif')) return 'image/avif';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.mp4') || lower.endsWith('.m4v') || lower.endsWith('.hevc')) {
      return 'video/mp4';
    }
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    return 'application/octet-stream';
  }

  Future<String> _uploadFileToB2(
    File file,
    String fileId, {
    required String kind,
    String? contentType,
  }) async {
    final resolvedType = contentType ?? _guessContentType(fileId);
    final urlRes = await _performRequest(
      'POST',
      '/api/storage/upload-url',
      body: jsonEncode({
        'kind': kind,
        'fileId': fileId,
        'contentType': resolvedType,
      }),
    );
    if (urlRes.statusCode != 200) {
      throw Exception('Failed to get upload URL: ${urlRes.body}');
    }
    final data = jsonDecode(urlRes.body) as Map<String, dynamic>;
    final uploadUrl = data['uploadUrl'] as String?;
    final returnedFileId = data['fileId'] as String? ?? fileId;
    if (uploadUrl == null || uploadUrl.isEmpty) {
      throw Exception('Invalid upload URL response from server.');
    }

    final fileLength = await file.length();
    final request = http.StreamedRequest('PUT', Uri.parse(uploadUrl));
    request.contentLength = fileLength;
    request.headers['Content-Type'] =
        (data['contentType'] as String?) ?? resolvedType;

    final responseFuture = request.send();
    await for (final chunk in file.openRead()) {
      request.sink.add(chunk);
    }
    await request.sink.close();

    final streamedResponse = await responseFuture;
    if (streamedResponse.statusCode < 200 ||
        streamedResponse.statusCode >= 300) {
      final errBody = await streamedResponse.stream.bytesToString();
      throw Exception(
        'Direct upload failed (${streamedResponse.statusCode}): $errBody',
      );
    }
    return returnedFileId;
  }

  Future<String> getMemoryFileUrl(String fileId) async {
    if (!AppConfig.useB2Storage) {
      return '${AppConfig.appwriteEndpoint}/storage/buckets/${AppConfig.memoryLanesBucketId}/files/$fileId/view?project=${AppConfig.appwriteProjectId}';
    }
    final encoded = Uri.encodeQueryComponent(fileId);
    final response = await _performRequest(
      'GET',
      '/api/storage/file-url?kind=memory&fileId=$encoded',
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to get media URL: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final url = data['url'] as String?;
    if (url == null || url.isEmpty) {
      throw Exception('Server returned empty media URL.');
    }
    return url;
  }

  Future<Uint8List> downloadMemoryFileBytes(String fileId) async {
    if (!AppConfig.useB2Storage) {
      return await storage.getFileView(
        bucketId: AppConfig.memoryLanesBucketId,
        fileId: fileId,
      );
    }
    final signedUrl = await getMemoryFileUrl(fileId);
    final response = await http.get(Uri.parse(signedUrl));
    if (response.statusCode != 200) {
      throw Exception('Failed to download file (${response.statusCode})');
    }
    return response.bodyBytes;
  }

  Future<void> uploadProfilePicture(File file, String username) async {
    try {
      if (AppConfig.useB2Storage) {
        await _uploadFileToB2(
          file,
          username,
          kind: 'avatar',
          contentType: 'image/avif',
        );
        return;
      }

      try {
        await storage.deleteFile(
          bucketId: AppConfig.profileBucketId,
          fileId: username,
        );
      } catch (_) {}

      await storage.createFile(
        bucketId: AppConfig.profileBucketId,
        fileId: username,
        file: InputFile.fromPath(path: file.path, filename: '$username.avif'),
      );
    } catch (e) {
      throw Exception('Failed to upload profile picture: $e');
    }
  }

  Future<void> updateName(String name) async {
    try {
      await account.updateName(name: name);
    } catch (e) {
      throw Exception('Failed to update name: $e');
    }
  }

  Future<void> claimAuraPage(String username) async {
    if (isUsernameReserved(username)) {
      throw Exception('Username "$username" is reserved and cannot be used.');
    }
    final response = await _performRequest(
      'POST',
      '/api/aura-page',
      body: jsonEncode({'username': username, 'theme': '', 'enable': true}),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Failed to claim Aura Page: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> getAuraPage() async {
    final response = await _performRequest('GET', '/api/aura-page');
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else if (response.statusCode == 404) {
      return {};
    } else {
      throw Exception('Failed to load Aura Page: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> updateAuraTheme(String theme) async {
    final response = await _performRequest(
      'PATCH',
      '/api/aura-page/theme',
      body: jsonEncode({'theme': theme}),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else if (response.statusCode == 402) {
      throw Exception('Insufficient Aura');
    } else {
      throw Exception('Failed to update theme: ${response.body}');
    }
  }

  Future<void> updateAuraPage({
    String? username,
    bool? enable,
    String? theme,
    String? bio,
  }) async {
    if (enable != null) {
      final response = await _performRequest(
        'PATCH',
        '/api/aura-page/enable',
        body: jsonEncode({'enable': enable}),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to update enable status: ${response.body}');
      }
    }

    if (bio != null) {
      final response = await _performRequest(
        'PATCH',
        '/api/aura-page/bio',
        body: jsonEncode({'bio': bio}),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to update bio: ${response.body}');
      }
    }
  }

  Future<Map<String, dynamic>> getTasks() async {
    final response = await _performRequest('GET', '/api/tasks');
    if (response.statusCode == 200) {
      final decoded = await compute(_parseJson, response.body);
      if (decoded is List) {
        return {'tasks': decoded, 'username': null};
      } else if (decoded is Map) {
        return {
          'tasks': _asList(decoded['tasks'] ?? []),
          'username': decoded['username'],
        };
      }
      return {'tasks': [], 'username': null};
    } else {
      throw Exception('Failed to load tasks: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> createTask({
    required String name,
    String intensity = 'easy',
    String type = 'good',
    String taskCategory = 'normal',
    int? durationMinutes,
    bool isImageVerifiable = false,
  }) async {
    final response = await _performRequest(
      'POST',
      '/api/tasks',
      body: jsonEncode({
        'name': name,
        'intensity': intensity,
        'type': type,
        'taskCategory': taskCategory,
        if (durationMinutes != null) 'durationMinutes': durationMinutes,
        'isImageVerifiable': isImageVerifiable,
      }),
    );
    if (response.statusCode == 201) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to create task: ${response.body}');
    }
  }

  Future<void> deleteTask(String taskId) async {
    final response = await _performRequest('DELETE', '/api/tasks/$taskId');
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('Failed to delete task: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> completeNormalNonVerifiableTask(
    String taskId,
  ) async {
    final response = await _performRequest(
      'POST',
      '/api/tasks/$taskId/complete-normal-non-verifiable',
      body: jsonEncode({'verificationType': 'honor'}),
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception(
        'Failed to complete normal non-verifiable task: ${response.body}',
      );
    }
  }

  Future<Map<String, dynamic>> completeNormalImageVerifiableTask(
    String taskId,
    String imageBase64,
  ) async {
    final response = await _performRequest(
      'POST',
      '/api/tasks/$taskId/complete',
      body: jsonEncode({
        'verificationType': 'image',
        'imageBase64': imageBase64,
      }),
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception(
        'Failed to complete normal image verifiable task: ${response.body}',
      );
    }
  }

  Future<Map<String, dynamic>> completeBadTask(String taskId) async {
    final response = await _performRequest(
      'POST',
      '/api/tasks/$taskId/complete-bad',
      body: jsonEncode({'verificationType': 'bad_task_completion'}),
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to complete bad task: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> completeTimedTask(
    String taskId, {
    int? durationSpentMinutes,
  }) async {
    final body = <String, dynamic>{'verificationType': 'timed_completion'};
    if (durationSpentMinutes != null) {
      body['durationSpentMinutes'] = durationSpentMinutes;
    }

    final response = await _performRequest(
      'POST',
      '/api/tasks/$taskId/complete-timed',
      body: jsonEncode(body),
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to complete timed task: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> markTaskAsBad(String taskId) async {
    final response = await _performRequest(
      'PUT',
      '/api/tasks/$taskId/mark-bad',
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to mark task as bad: ${response.body}');
    }
  }

  Future<Map<String, dynamic>?> getSocialBlockerData() async {
    final response = await _performRequest('GET', '/api/social-blocker/get');
    if (response.statusCode == 200) {
      final data = await compute(_parseJson, response.body);
      if (data is Map<String, dynamic> && data.isNotEmpty) {
        return data;
      }
      return {};
    } else if (response.statusCode == 404) {
      return null;
    } else {
      throw Exception('Failed to get social blocker data: ${response.body}');
    }
  }

  Future<void> setupSocialBlocker({
    required int socialEndDays,
    required String socialPassword,
  }) async {
    final user = await account.get();
    final response = await _performRequest(
      'POST',
      '/api/social-blocker',
      body: jsonEncode({
        'userId': user.$id,
        'socialEnd': socialEndDays,
        'socialPassword': socialPassword,
      }),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Failed to set up social blocker: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> completeSocialBlocker() async {
    final user = await account.get();
    final response = await _performRequest(
      'POST',
      '/api/social-blocker/end',
      body: jsonEncode({
        'hasEnded': true,
        'userId': user.$id,
        'email': user.email,
      }),
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to complete social blocker: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> giveUpSocialBlocker() async {
    final response = await _performRequest(
      'DELETE',
      '/api/social-blocker/giveup',
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to give up on social blocker: ${response.body}');
    }
  }

  Future<Map<String, dynamic>?> getStudyPlan() async {
    final clientDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final response = await _performRequest(
      'GET',
      '/api/study-plan?clientDate=$clientDate',
    );

    if (response.statusCode == 200) {
      if (response.body.isEmpty ||
          response.body == "null" ||
          response.body == "{}") {
        return null;
      }
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else if (response.statusCode == 404) {
      return null;
    } else {
      final body = response.body.toLowerCase();
      if (body.contains('not found') || body.contains('no study plan')) {
        return null;
      }
      throw Exception('Failed to get study plan: ${response.body}');
    }
  }

  Future<List<dynamic>> generateTimetablePreview({
    required Map<String, List<Map<String, String>>> chapters,
    required DateTime deadline,
  }) async {
    final clientDate = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final body = {
      'chapters': chapters,
      'deadline': DateFormat('yyyy-MM-dd').format(deadline),
      'clientDate': clientDate,
    };

    final response = await _performRequest(
      'POST',
      '/api/study-plan/generate',
      body: jsonEncode(body),
    );

    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as List<dynamic>;
    } else {
      throw Exception('Failed to generate timetable preview: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> saveStudyPlan({
    required List<Map<String, dynamic>> subjects,
    required Map<String, List<Map<String, String>>> chapters,
    required DateTime deadline,
    required List<Map<String, dynamic>> timetable,
  }) async {
    final body = {
      'subjects': subjects,
      'chapters': chapters,
      'deadline': DateFormat('yyyy-MM-dd').format(deadline),
      'timetable': timetable,
    };

    final response = await _performRequest(
      'POST',
      '/api/study-plan',
      body: jsonEncode(body),
    );

    if (response.statusCode == 201) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to save study plan: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> completeStudyPlanTask(
    String taskId,
    String dateOfTask,
  ) async {
    final clientDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final response = await _performRequest(
      'POST',
      '/api/study-plan/tasks/$taskId/complete',
      body: jsonEncode({'clientDate': clientDate, 'dateOfTask': dateOfTask}),
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to complete task: ${response.body}');
    }
  }

  Future<void> deleteStudyPlan() async {
    final response = await _performRequest('DELETE', '/api/study-plan');
    if (response.statusCode != 204) {
      throw Exception('Failed to delete study plan: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> createHabit({
    required String habitName,
    required String habitGoal,
    required String habitLocation,
    DateTime? createdAt,
    List<String>? completedDays,
  }) async {
    final cdJson = jsonEncode(completedDays ?? <String>[]);
    final body = {
      'habitName': habitName,
      'habitGoal': habitGoal,
      'habitLocation': habitLocation,
      'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      'completedDays': cdJson,
    };

    final response = await _performRequest(
      'POST',
      '/api/habit',
      body: jsonEncode(body),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    }
    throw Exception('Failed to add habit: ${response.body}');
  }

  Future<List<dynamic>> getHabits() async {
    final res = await _performRequest('GET', '/api/habit');
    if (res.statusCode != 200) {
      throw Exception('Failed to load habits: ${res.body}');
    }
    final data = await compute(_parseJson, res.body);
    List habits;
    if (data is List) {
      habits = data;
    } else if (data is Map) {
      habits =
          (data['habits'] ??
                  data['documents'] ??
                  data['items'] ??
                  data['data'] ??
                  [])
              as List;
    } else {
      habits = [];
    }
    for (final h in habits) {
      if (h is Map && h['completedDays'] is String) {
        final s = h['completedDays'] as String;
        if (s.trim().isEmpty) {
          h['completedDays'] = <String>[];
        } else {
          try {
            final parsed = jsonDecode(s);
            if (parsed is List) {
              h['completedDays'] = List<String>.from(
                parsed.map((e) => e.toString()),
              );
              continue;
            }
          } catch (_) {}
          h['completedDays'] = s
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      }
    }
    return habits;
  }

  Future<Map<String, dynamic>> incrementHabitCompletedTimes(
    String habitId, {
    required List<String> completedDays,
  }) async {
    final cdJson = jsonEncode(completedDays);
    final response = await _performRequest(
      'PUT',
      '/api/habit',
      body: jsonEncode({
        'habitId': habitId,
        'completedDays': cdJson,
        'incrementCompletedTimes': 1,
      }),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Failed to update habit: ${response.body}');
    }
    return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
  }

  Future<void> saveHabitReminderLocal(
    String habitId,
    List<String> reminders,
  ) async {
    final existing = await _storage.read(key: 'habit_reminders');
    Map<String, dynamic> map = {};
    if (existing != null && existing.isNotEmpty) {
      try {
        map = jsonDecode(existing);
      } catch (_) {
        map = {};
      }
    }
    map[habitId] = reminders;
    await _storage.write(key: 'habit_reminders', value: jsonEncode(map));
  }

  Future<List<String>?> getHabitReminderLocal(String habitId) async {
    final existing = await _storage.read(key: 'habit_reminders');
    if (existing == null) return null;
    try {
      final map = jsonDecode(existing);
      final v = map[habitId];
      if (v is List) return List<String>.from(v.map((e) => e.toString()));
    } catch (_) {}
    return null;
  }

  Future<void> deleteHabit(String habitId) async {
    final res = await _performRequest(
      'DELETE',
      '/api/habit',
      body: jsonEncode({'habitId': habitId}),
    );
    if (res.statusCode != 200 && res.statusCode != 204) {
      throw Exception('Failed to delete habit: ${res.body}');
    }
  }

  Future<Map<String, dynamic>> editHabit({
    required String habitId,
    String? habitName,
    String? habitLocation,
    String? habitGoal,
    List<String>? completedDays,
  }) async {
    final body = <String, dynamic>{'habitId': habitId};
    if (habitName != null) body['habitName'] = habitName;
    if (habitLocation != null) body['habitLocation'] = habitLocation;
    if (habitGoal != null) body['habitGoal'] = habitGoal;
    if (completedDays != null) body['completedDays'] = completedDays;

    final response = await _performRequest(
      'PATCH',
      '/api/habit',
      body: jsonEncode(body),
    );

    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to edit habit: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> editBadHabit({
    required String habitId,
    String? habitName,
    String? habitGoal,
    String? severity,
    List<String>? completedDays,
  }) async {
    final body = <String, dynamic>{'habitId': habitId};
    if (habitName != null) body['habitName'] = habitName;
    if (habitGoal != null) body['habitGoal'] = habitGoal;
    if (severity != null) body['severity'] = severity;
    if (completedDays != null) body['completedDays'] = completedDays;

    final response = await _performRequest(
      'PATCH',
      '/api/bad-habit',
      body: jsonEncode(body),
    );

    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to edit bad habit: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> createBadHabit({
    required String habitName,
    required String severity,
    String? habitGoal,
    List<String>? completedDays,
  }) async {
    final payload = {
      'habitName': habitName,
      'severity': severity,
      'habitGoal': habitGoal,
      'completedDays': completedDays ?? <String>[],
    };
    print('DEBUG: createBadHabit payload: ${jsonEncode(payload)}');
    final response = await _performRequest(
      'POST',
      '/api/bad-habit',
      body: jsonEncode(payload),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    }
    throw Exception('Failed to add bad habit: ${response.body}');
  }

  Future<List<dynamic>> getBadHabits() async {
    final res = await _performRequest('GET', '/api/bad-habit');
    if (res.statusCode != 200) {
      throw Exception('Failed to load bad habits: ${res.body}');
    }
    final data = await compute(_parseJson, res.body);
    if (data is List) return data;
    if (data is Map) {
      return (data['data'] ?? data['items'] ?? []) as List;
    }
    return [];
  }

  Future<Map<String, dynamic>> incrementBadHabit(
    String habitId, {
    int incrementBy = 1,
    List<String>? completedDays,
  }) async {
    final payload = <String, dynamic>{
      'habitId': habitId,
      'incrementBy': incrementBy,
    };
    if (completedDays != null) {
      payload['completedDays'] = completedDays;
    }
    final response = await _performRequest(
      'PUT',
      '/api/bad-habit',
      body: jsonEncode(payload),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Failed to update bad habit: ${response.body}');
    }
    return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
  }

  Future<void> deleteBadHabit(String habitId) async {
    final res = await _performRequest(
      'DELETE',
      '/api/bad-habit',
      body: jsonEncode({'habitId': habitId}),
    );
    if (res.statusCode != 200 && res.statusCode != 204) {
      throw Exception('Failed to delete bad habit: ${res.body}');
    }
  }

  Future<Map<String, dynamic>> getTasksAndHabits() async {
    final resp = await _performRequest('GET', '/api/tasks');

    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = await compute(_parseJson, resp.body);

      if (data is Map<String, dynamic>) {
        return {
          'tasks': (data['tasks'] as List?) ?? [],
          'habits': (data['habits'] as List?) ?? [],
          'badHabits': (data['badHabits'] as List?) ?? [],
          'studyPlan': data['studyPlan'],
          'userId': data['userId'],
          'name': data['name'],
          'email': data['email'],
          'aura': data['aura'],
          'validationCount': data['validationCount'],
          'lastValidationResetDate': data['lastValidationResetDate'],
          'quote': data['quote'],
          'username': data['username'],
          'e2e': data['e2e'],
        };
      } else if (data is List) {
        return {
          'tasks': data,
          'habits': const [],
          'badHabits': const [],
          'studyPlan': null,
          'userId': null,
          'name': null,
          'email': null,
          'aura': null,
          'validationCount': null,
          'lastValidationResetDate': null,
          'quote': null,
          'username': null,
        };
      }
    }

    throw Exception('Failed to fetch tasks: ${resp.statusCode} ${resp.body}');
  }

  Future<void> setupMemoryLanes({required bool e2e}) async {
    final response = await _performRequest(
      'POST',
      '/api/memory-lanes/setup',
      body: jsonEncode({'e2e': e2e}),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Failed to setup Memory Lanes: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> createMemory({
    required String name,
    required String description,
    required bool isPublic,
    String? tag,
    String? tagColor,
    String? mood,
    String? createdAt,
    List<String>? files,
  }) async {
    final body = {
      'name': name,
      'description': description,
      'public': isPublic,
      'createdAt': createdAt ?? DateTime.now().toIso8601String(),
    };
    if (tag != null) body['tag'] = tag;
    if (tagColor != null) body['tagColor'] = tagColor;
    if (mood != null) body['mood'] = mood;
    if (files != null) body['files'] = files;

    final response = await _performRequest(
      'POST',
      '/api/memory-lanes',
      body: jsonEncode(body),
    );

    if (response.statusCode == 201) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to create memory: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> editMemory(
    String memoryId, {
    String? name,
    String? description,
    bool? isPublic,
    String? tag,
    String? tagColor,
    String? mood,
    String? createdAt,
    List<String>? files,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (description != null) body['description'] = description;
    if (isPublic != null) body['public'] = isPublic;
    if (createdAt != null) body['createdAt'] = createdAt;
    if (tag != null) body['tag'] = tag;
    if (tagColor != null) body['tagColor'] = tagColor;
    if (mood != null) body['mood'] = mood;
    if (files != null) body['files'] = files;

    final response = await _performRequest(
      'PUT',
      '/api/memory-lanes/$memoryId',
      body: jsonEncode(body),
    );

    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to edit memory: ${response.body}');
    }
  }

  Future<String> uploadMemoryFile(
    File file,
    String fileId, {
    bool isPublic = false,
  }) async {
    try {
      if (AppConfig.useB2Storage) {
        return await _uploadFileToB2(file, fileId, kind: 'memory');
      }

      List<String>? permissions;
      if (isPublic) {
        final user = await account.get();
        permissions = [
          Permission.read(Role.any()),
          Permission.read(Role.user(user.$id)),
          Permission.update(Role.user(user.$id)),
          Permission.delete(Role.user(user.$id)),
        ];
      }

      final result = await storage.createFile(
        bucketId: AppConfig.memoryLanesBucketId,
        fileId: fileId,
        file: InputFile.fromPath(path: file.path, filename: fileId),
        permissions: permissions,
      );
      return result.$id;
    } catch (e) {
      throw Exception('Failed to upload file: $e');
    }
  }

  Future<void> deleteFile(String fileId) async {
    try {
      if (AppConfig.useB2Storage) {
        final response = await _performRequest(
          'DELETE',
          '/api/storage/file',
          body: jsonEncode({'kind': 'memory', 'fileId': fileId}),
        );
        if (response.statusCode != 200 && response.statusCode != 404) {
          throw Exception('Server returned ${response.statusCode}: ${response.body}');
        }
        return;
      }

      await storage.deleteFile(
        bucketId: AppConfig.memoryLanesBucketId,
        fileId: fileId,
      );
    } catch (e) {
      throw Exception('Failed to delete file: $e');
    }
  }

  Future<void> deleteMemory(String memoryId, {List<String>? fileIds}) async {
    if (fileIds != null) {
      for (final fileId in fileIds) {
        try {
          await deleteFile(fileId);
        } catch (e) {
          print('Failed to delete file $fileId: $e');
        }
      }
    }

    final endpoint = '/api/memory-lanes/$memoryId';
    final response = await _performRequest('DELETE', endpoint);
    if (response.statusCode == 200) return;
    if (response.statusCode == 404) throw Exception('Memory not found');
    throw Exception(
      'Failed to delete memory: ${response.statusCode} ${response.body}',
    );
  }

  Future<Map<String, dynamic>> getPublicMemory(String memoryId) async {
    final response = await _performRequest(
      'GET',
      '/api/public/memories/$memoryId',
    );
    if (response.statusCode == 200) {
      return (await compute(_parseJson, response.body)) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to load public memory: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> getMemories({int? length, int? offset}) async {
    String endpoint = '/api/memory-lanes';
    final queryParams = <String>[];
    if (length != null) {
      queryParams.add('length=$length');
    }
    if (offset != null) {
      queryParams.add('offset=$offset');
    }
    if (queryParams.isNotEmpty) {
      endpoint += '?${queryParams.join('&')}';
    }

    final response = await _performRequest('GET', endpoint);

    if (response.statusCode == 200) {
      final data = await compute(_parseJson, response.body);
      if (data is Map<String, dynamic>) {
        return data;
      }
      return {'documents': []};
    } else {
      throw Exception('Failed to load memories: ${response.body}');
    }
  }

  Future<Map<String, String>> _getHeaders({bool forceRefresh = false}) async {
    final token = await getJwtToken(forceRefresh: forceRefresh);
    return {
      'Authorization': token != null ? 'Bearer $token' : '',
      'Content-Type': 'application/json',
    };
  }

  Future<void> createProfile(String name, String email) async {
    final resp = await _performRequest(
      'POST',
      '/api/users',
      body: jsonEncode({'name': name, 'email': email}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception(
        'Failed to create profile: ${resp.statusCode} ${resp.body}',
      );
    }
  }
}
