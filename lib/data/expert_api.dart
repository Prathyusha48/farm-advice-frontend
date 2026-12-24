import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'contracts.dart';
import 'farm_api.dart';

class ExpertApi {
  ExpertApi(String base, String key) : client = service(base, key);
  final Dio client;
  Future<List<Question>> list() async {
    final data = (await client.get<List<dynamic>>('/api/expert/cases')).data!;
    return [
      for (final row in data)
        Question({
          ...Map<String, Object?>.from(row),
          'response': row['draft'] ?? row['response'] ?? '',
          'server_case_id': row['case_id'],
        }),
    ];
  }

  Future<void> save(
    Question q,
    Rank rank,
    Review status,
    String text,
    String language,
  ) async {
    await client.patch(
      '/api/expert/cases/${q.id}',
      data: {
        'priority': rank.name,
        'expert_status': status.name,
        'response': text,
        'response_language': language,
        'revision': q.row['revision'],
      },
    );
  }

  Future<Uint8List> photo(String id) async => Uint8List.fromList(
    (await client.get<List<int>>(
      '/api/expert/cases/$id/photo',
      options: Options(responseType: ResponseType.bytes),
    )).data!,
  );
}
