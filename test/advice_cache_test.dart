import 'package:farm_advice/data/farm_api.dart';
import 'package:farm_advice/data/database.dart';
import 'package:farm_advice/data/mobile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

void main() {
  test('offline cache distinguishes expert corrections from first advice and removes withdrawn advice', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, v) => migrate(db, 0, v),
      ),
    );
    final api = HttpFarmApi('http://127.0.0.1', const Uuid().v4());
    addTearDown(() async {
      api.client.close();
      await db.close();
    });
    final queue = QueueStore(db, api, api, api, network: () async => false);
    await queue.save('test', 'hi', null);
    await db.update('local_questions', {
      'server_case_id': 'FA-1',
      'submission_status': 'synced',
    });
    final row = <String, dynamic>{
      'case_id': 'FA-1',
      'expert_status': 'responded',
      'response': 'परीक्षण',
      'response_language': 'hi',
      'responded_at': '2026-01-01T12:00:00Z',
      'ai': {
        'state': 'completed',
        'advice': 'जाँच',
        'language': 'hi',
        'sources': [
          {'chunk': 'example'},
        ],
        'available_at': '2026-01-01T11:00:00Z',
      },
    };
    Future<void> refresh() async {
      final q = (await queue.list()).single;
      await queue.refresh(q, api.decode(q, row));
    }

    await refresh();
    await refresh();
    await queue.sync();
    final replies = (await queue.list()).single.replies;
    expect(replies, hasLength(2));
    expect(
      replies.singleWhere(
        (r) => r['response_type'] == 'AI',
      )['source_references'],
      contains('example'),
    );
    row['ai'] = {'state': 'completed', 'advice': null};
    await refresh();
    expect(
      (await queue.list()).single.replies.single['response_text'],
      'परीक्षण',
    );
  });
}
