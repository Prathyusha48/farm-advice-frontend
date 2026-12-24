import 'dart:convert';

import 'package:dio/dio.dart' show DioException;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';
import 'package:workmanager/workmanager.dart';

import '../app/config.dart';
import 'contracts.dart';
import 'database.dart';
import 'farm_api.dart';
import 'mock.dart';

@pragma('vm:entry-point')
void dispatch() {
  Workmanager().executeTask((task, data) async {
    try {
      await (await repository()).sync();
      return true;
    } catch (_) {
      return false;
    }
  });
}

Future<void>? _initialization;
Future<void> initializeWorker() =>
    _initialization ??= Workmanager().initialize(dispatch);

Future<void> schedule() async {
  if (!Platform.isAndroid) return;
  await initializeWorker();
  await Workmanager().registerPeriodicTask(
    'farm.sync',
    'sync',
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
  );
}

Future<LocalQuestionRepository> repository() async {
  final db = await openStore(demo: Config.mock);
  if (!Config.mock) {
    final key = await db.transaction((tx) async {
      await tx.insert('installation', {
        'id': 1,
        'device_key': const Uuid().v4(),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      return (await tx.query('installation')).single['device_key'] as String;
    });
    final api = HttpFarmApi(Config.endpoint, key);
    return QueueStore(db, api, api, api);
  }
  final mock = MockCentre(db);
  return QueueStore(db, mock, mock, DemoFarmer());
}

class QueueStore implements LocalQuestionRepository {
  final Database db;
  final CaseRepository remote;
  final AdviceRepository advice;
  final FarmerRepository farmer;
  final Future<bool> Function() network;
  final Future<Directory> Function() documents;
  QueueStore(
    this.db,
    this.remote,
    this.advice,
    this.farmer, {
    this.network = connected,
    this.documents = getApplicationDocumentsDirectory,
  });
  static const table = 'local_questions';
  Future<void> event(
    Transaction tx,
    String id,
    String type, [
    String? error,
  ]) async {
    if (kDebugMode) debugPrint('${id.substring(0, 8)} $type ${error ?? ""}');
    await tx.insert('sync_logs', {
      'submission_id': id,
      'timestamp': utc(),
      'event_type': type,
      'error_message': error,
    });
  }

  @override
  Future<List<Question>> list() => db.transaction((tx) async {
    final answers = await tx.query('local_responses');
    return [
      for (final row in await tx.query(table, orderBy: 'created_at DESC'))
        Question(
          row,
          answers
              .where((a) => a['local_question_id'] == row['local_id'])
              .toList(),
        ),
    ];
  });
  @override
  Future<Question> save(String text, String language, XFile? photo) async {
    final id = const Uuid().v4(), now = utc();
    if (kDebugMode) debugPrint('Question created ${id.substring(0, 8)}');
    String? path;
    if (photo != null) {
      path = '${(await documents()).path}/$id.jpg';
      await photo.saveTo(path);
      if (await File(path).length() == 0) throw const FileSystemException();
    }
    final row = {
      'submission_id': id,
      'question_text': text,
      'preferred_language': language,
      'crop_type': 'cotton',
      'created_at': now,
      'updated_at': now,
      'photo_path': path,
      'farmer_id': farmer.farmerId,
      'submission_status': Submission.pending.name,
      'ai_status': Ai.notStarted.name,
      'expert_status': Review.notRequired.name,
    };
    await db.transaction((tx) async {
      await tx.insert(table, row);
      if (photo != null) await event(tx, id, 'photo saved');
      await event(tx, id, 'saved locally');
    });
    // A constrained job can wake the process before the periodic fallback.
    // Once committed, scheduler failures must never be reported as save failures.
    if (Platform.isAndroid) {
      try {
        if (!await network()) {
          await initializeWorker();
          await Workmanager().registerOneOffTask(
            'farm.offline.$id',
            'sync',
            constraints: Constraints(networkType: NetworkType.connected),
          );
        }
      } catch (error) {
        if (kDebugMode) debugPrint('Schedule upload: ${error.runtimeType}');
      }
    }
    return Question(row);
  }

  @override
  Future<void> sync({bool force = false}) async {
    final now = utc();
    await db.update(
      table,
      {'submission_status': Submission.pending.name, 'lease': null},
      where: 'submission_status=? AND retry_at<=?',
      whereArgs: [Submission.syncing.name, now],
    );
    if (!await network()) return;
    final api = remote is HttpFarmApi ? remote as HttpFarmApi : null;
    if (api != null && Platform.isAndroid) {
      try {
        final code = await SharedPreferencesAsync().getString('language');
        if (code != null) await api.preference(code);
      } catch (_) {
        debugPrint('Language sync deferred');
      }
    }
    final rows = await db.query(
      table,
      orderBy: "submission_status='synced',created_at",
    );
    Map<String, RecordMap>? updates;
    for (final row in rows) {
      var q = Question(row);
      if (q.uploaded) {
        if (api != null && q.live) {
          if (updates == null) {
            try {
              updates = await api.history();
            } catch (_) {
              return;
            }
          }
          final record = updates[q.id];
          if (record != null) {
            q = Question(
              row,
              await db.query(
                'local_responses',
                where: 'local_question_id=?',
                whereArgs: [row['local_id']],
              ),
            );
            await refresh(q, api.decode(q, record));
            final ai = record['ai'] as Map?;
            if (ai?['advice'] != null &&
                ai?['acknowledged_at'] == null &&
                (await db.query(
                  'local_responses',
                  where: 'server_response_id=? AND response_text=?',
                  whereArgs: ['${record["case_id"]}-ai', ai?['advice']],
                )).isNotEmpty) {
              try {
                await api.client.post('/api/questions/${q.id}/ack', data: {});
              } on DioException {
                /* Retry on next sync. */
              }
            }
          }
        } else if (api == null && q.active) {
          await refresh(q);
        }
        continue;
      }
      if (q.state == Submission.syncing ||
          (!force && (row['retry_at'] as String? ?? '').compareTo(now) > 0)) {
        continue;
      }
      await upload(q);
    }
  }

  Future<void> upload(Question q) async {
    final token = const Uuid().v4();
    String after(int seconds) => DateTime.now()
        .toUtc()
        .add(Duration(seconds: seconds))
        .toIso8601String();
    final claimed = await db.transaction((tx) async {
      final n = await tx.update(
        table,
        {
          'lease': token,
          'updated_at': utc(),
          'submission_status': Submission.syncing.name,
          'retry_at': after(60),
        },
        where: 'submission_id=? AND submission_status=? AND updated_at=?',
        whereArgs: [q.id, q.state.name, q.row['updated_at']],
      );
      if (n > 0) await event(tx, q.id, 'sync started');
      return n > 0;
    });
    if (!claimed) return;
    Future<void> finish(
      Map<String, Object?> fields,
      String type, [
      String? error,
    ]) => db.transaction((tx) async {
      final changed = await tx.update(
        table,
        {...fields, 'updated_at': utc(), 'last_error': error, 'lease': null},
        where: 'submission_id=? AND lease=?',
        whereArgs: [q.id, token],
      );
      if (changed > 0) await event(tx, q.id, type, error);
    });
    try {
      if (!await remote.reachable().timeout(const Duration(seconds: 5))) {
        throw StateError('unavailable');
      }
      final photo = q.photo == null ? null : XFile(q.photo!);
      if (photo != null && await photo.length() == 0) {
        throw const FileSystemException();
      }
      final ack = await remote
          .submit(q, photo)
          .timeout(const Duration(seconds: 15));
      await finish({
        'submission_status': Submission.synced.name,
        'server_case_id': ack.caseId,
        'server_received_at': ack.received,
        'synced_at': utc(),
        'priority': ack.priority.name,
        'requires_expert': ack.requiresExpert ? 1 : 0,
        'ai_status': Ai.queued.name,
        if (remote is HttpFarmApi) 'expert_status': Review.pending.name,
        'retry_at': null,
      }, 'acknowledged');
    } catch (e) {
      final n = (q.row['retry_count'] as int) + 1;
      await finish(
        {
          'submission_status': Submission.failed.name,
          'retry_count': n,
          'retry_at': after(5 << n.clamp(0, 6)),
        },
        'sync failed',
        e is FileSystemException ? 'photo' : e.runtimeType.toString(),
      );
    }
  }

  Future<void> refresh(Question q, [Update? cached]) async {
    final Update result;
    try {
      result =
          cached ?? await advice.poll(q).timeout(const Duration(seconds: 10));
    } catch (_) {
      return;
    }
    final server = result.server;
    final rank = server?['priority'] ?? q.rank.name;
    final published = server?['responded_at'];
    final ai = server?['ai'] as Map?;
    final oldAi = q.replies
        .where((r) => r['response_type'] == 'AI')
        .firstOrNull;
    final oldExpert = q.replies
        .where((r) => r['response_type'] == 'Expert')
        .firstOrNull;
    if ((server == null || ai?['advice'] == oldAi?['response_text']) &&
        q.review == result.review &&
        q.ai == result.ai &&
        rank == q.rank.name &&
        (server == null || published == oldExpert?['created_at'])) {
      return;
    }
    final now = utc();
    await db.transaction((tx) async {
      if (await tx.update(
            table,
            {
              'updated_at': now,
              'expert_status': result.review.name,
              'priority': rank,
              'ai_status': result.ai.name,
            },
            where: 'submission_id=? AND updated_at=?',
            whereArgs: [q.id, q.row['updated_at']],
          ) ==
          0) {
        return;
      }
      if (server != null && ai?['advice'] != oldAi?['response_text']) {
        if (ai?['advice'] == null) {
          await tx.delete(
            'local_responses',
            where: 'local_question_id=? AND response_type=?',
            whereArgs: [q.row['local_id'], 'AI'],
          );
        } else {
          await tx.insert('local_responses', {
            'local_question_id': q.row['local_id'],
            'response_type': 'AI',
            'server_response_id': '${server["case_id"]}-ai',
            'response_text': ai!['advice'],
            'response_language': ai['language'],
            'source_references': jsonEncode(ai['sources']),
            'created_at': ai['available_at'],
            'received_at': now,
            'is_mock': 0,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      final type = server == null && result.ai == Ai.completed
          ? 'AI'
          : 'Expert';
      if (result.message != null &&
          (server == null || published != oldExpert?['created_at'])) {
        await tx.insert(
          'local_responses',
          {
            'local_question_id': q.row['local_id'],
            'response_type': type,
            'response_text': result.message,
            'response_language': server?['response_language'] ?? q.language,
            'server_response_id': server?['case_id'],
            'source_references': '[]',
            'created_at': published ?? now,
            'received_at': now,
            'is_mock': server == null ? 1 : 0,
          },
          conflictAlgorithm: server == null
              ? ConflictAlgorithm.ignore
              : ConflictAlgorithm.replace,
        );
      }
      await event(
        tx,
        q.id,
        result.review == Review.pending
            ? 'escalated'
            : result.message != null
            ? '$type response received'
            : result.ai.name,
      );
    });
  }
}
