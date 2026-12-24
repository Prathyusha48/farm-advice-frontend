import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import 'contracts.dart';

Dio service(String url, String key) => Dio(
  BaseOptions(
    baseUrl: url,
    connectTimeout: const Duration(seconds: 4),
    receiveTimeout: const Duration(seconds: 10),
    sendTimeout: const Duration(seconds: 12),
    headers: {'Authorization': 'Bearer $key'},
  ),
);

class HttpFarmApi implements FarmApi {
  HttpFarmApi(String url, String key) : client = service(url, key);
  @override
  final Dio client;
  String? sentLanguage;
  Future<void> preference(String code) async {
    if (sentLanguage == code) return;
    await client.put('/api/me', data: {'language': code});
    sentLanguage = code;
  }

  Future<Map<String, RecordMap>> history() async {
    final rows = (await client.get<List<dynamic>>('/api/questions')).data!;
    return {
      for (final row in rows)
        row['submission_id'] as String: Map<String, Object?>.from(row),
    };
  }

  @override
  String get farmerId => 'local-device';
  @override
  Future<bool> reachable() async =>
      (await client.get<Map<String, dynamic>>('/api/health')).data?['ok'] ==
      true;
  @override
  Future<Receipt> submit(Question q, XFile? photo) async {
    final fields = {...q.toDto()}..remove('farmer_id');
    if (photo != null) {
      fields['photo'] = await MultipartFile.fromFile(
        photo.path,
        filename: 'crop.jpg',
      );
    }
    final row = (await client.post<Map<String, dynamic>>(
      '/api/questions',
      data: FormData.fromMap(fields),
    )).data!;
    if (row['submission_id'] != q.id) throw StateError('Wrong receipt');
    return (
      caseId: row['case_id'] as String,
      received: row['server_received_at'] as String,
      priority: Rank.values.byName(row['priority']),
      requiresExpert: true,
    );
  }

  @override
  Future<Update> poll(Question q) async {
    final row = (await client.get<Map<String, dynamic>>(
      '/api/questions/${q.id}',
    )).data!;
    return decode(q, row);
  }

  Update decode(Question q, RecordMap row) {
    if (row['case_id'] != q.row['server_case_id']) {
      throw StateError('Unexpected case');
    }
    return (
      ai: Ai.values.byName((row['ai'] as Map?)?['state'] ?? 'notStarted'),
      review: Review.values.byName(row['expert_status'] as String),
      message: row['response'] as String?,
      server: row,
    );
  }
}
