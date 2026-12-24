// Run explicitly against a development server. Creates one synthetic, resolved case.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:farm_advice/data/farm_api.dart';
import 'package:farm_advice/data/expert_api.dart';
import 'package:farm_advice/data/contracts.dart';
import 'package:farm_advice/data/database.dart';
import 'package:farm_advice/data/mobile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

void main() {
  test('real HTTP: queue, ownership, photo, draft, response, revision and offline cache', () async {
    const url = 'http://127.0.0.1:8765';
    final api = HttpFarmApi(url, const Uuid().v4());
    final other = HttpFarmApi(url, const Uuid().v4());
    final expert = ExpertApi(
      url,
      File('.tools/expert-key.txt').readAsStringSync().trim(),
    );
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, v) => migrate(db, 0, v),
      ),
    );
    final dir = await Directory.systemTemp.createTemp('farm-integration');
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
      for (final client in [api.client, other.client, expert.client]) {
        client.close(force: true);
      }
    });
    bool online = false;
    final queue = QueueStore(
      db,
      api,
      api,
      api,
      network: () async => online,
      documents: () async => dir,
    );
    Future<Question> current() async => (await queue.list()).single;
    final photo = XFile('web/icons/Icon-192.png');
    final q = await queue.save(
      'పత్తి • परीक्षण • Phase 2 integration check',
      'te',
      photo,
    );
    expect((await current()).uploaded, isFalse);
    online = true;
    await queue.sync();
    final saved = await current();
    expect(
      saved.state,
      Submission.synced,
      reason: saved.row['last_error']?.toString(),
    );
    expect(saved.rank, Rank.high);
    expect(saved.review, Review.pending);
    final replay = await api.submit(saved, photo);
    expect(replay.received, saved.row['server_received_at']);
    Matcher rejected(int status) => throwsA(
      isA<DioException>().having(
        (e) => e.response?.statusCode,
        'status',
        status,
      ),
    );
    await expectLater(other.poll(saved), rejected(404));
    await expectLater(api.client.get('/api/expert/cases'), rejected(403));
    await expectLater(api.submit(saved, null), rejected(409));
    Future<Question> getCase() async =>
        (await expert.list()).singleWhere((r) => r.id == q.id);
    final first = await getCase();
    expect(first.body, q.body);
    expect(await expert.photo(q.id), await photo.readAsBytes());
    await expert.save(first, Rank.high, Review.inReview, 'Private draft', 'te');
    await expectLater(
      expert.save(first, Rank.low, Review.pending, '', 'te'),
      rejected(409),
    );
    await queue.sync();
    expect((await current()).rank, Rank.high);
    expect((await current()).replies, isEmpty);
    final draft = await getCase();
    await expectLater(
      expert.save(draft, Rank.high, Review.responded, '  ', 'te'),
      rejected(422),
    );
    await expert.save(
      draft,
      Rank.high,
      Review.responded,
      'నమూనా సమాధానం',
      'te',
    );
    await queue.sync();
    expect((await current()).review, Review.responded);
    await expert.save(
      await getCase(),
      Rank.high,
      Review.resolved,
      'పరీక్ష పూర్తయింది',
      'te',
    );
    await queue.sync();
    online = false;
    await queue.sync();
    final result = await current();
    expect(result.review, Review.resolved);
    expect(result.replies.single['response_text'], 'పరీక్ష పూర్తయింది');
    expect(result.replies.single['response_language'], 'te');
    expect(result.replies.single['is_mock'], 0);
    expect(result.ai, anyOf(Ai.queued, Ai.processing, Ai.escalated));
  });
}
