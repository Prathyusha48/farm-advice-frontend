import 'dart:io';

import 'package:intl/date_symbol_data_local.dart';
import 'package:farm_advice/app/state.dart';
import 'package:farm_advice/features/farmer.dart';

import 'package:farm_advice/data/contracts.dart';
import 'package:farm_advice/data/database.dart';
import 'package:farm_advice/data/mobile.dart';
import 'package:farm_advice/data/mock.dart';
import 'package:farm_advice/data/expert_store.dart';
import 'package:farm_advice/features/expert.dart';
import 'package:farm_advice/core/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class Centre extends MockCentre {
  Centre(super.db);
  bool up = false;
  @override
  Future<bool> reachable() async => up;
}

void main() {
  setUpAll(() => initializeDateFormatting());
  for (final locale in Strings.supportedLocales) {
    testWidgets('offline home ${locale.languageCode}', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            history.overrideWith((_) async => []),
            online.overrideWith((_) => Stream.value(false)),
          ],
          child: MaterialApp(
            theme: theme(),
            locale: locale,
            supportedLocales: Strings.supportedLocales,
            localizationsDelegates: Strings.localizationsDelegates,
            home: const Farmer('home', null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(lookupStrings(locale).ask), findsOneWidget);
    });
  }
  test('offline photo, restart, failure, concurrent retry, receipt replay and cached advice', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('farmtest');
    Future<Database> open() => databaseFactoryFfi.openDatabase(
      '${dir.path}/questions.db',
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, v) => migrate(db, 0, v),
      ),
    );
    var db = await open();
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
    bool network = false;
    QueueStore queue(Centre c) => QueueStore(
      db,
      c,
      c,
      DemoFarmer(),
      network: () async => network,
      documents: () async => dir,
    );
    var local = queue(Centre(db));
    final source = await File('${dir.path}/temp.jpg').writeAsBytes([1, 2, 3]);
    final saved = await local.save('పత్తి', 'te', XFile(source.path));
    await source.delete();
    await local.sync();
    await db.close();
    db = await open();
    final remote = Centre(db);
    local = queue(remote);
    Future<Question> read() async => (await local.list()).single;
    expect((await read()).state, Submission.pending);
    expect(await File((await read()).photo!).readAsBytes(), [1, 2, 3]);
    network = true;
    await local.sync();
    expect((await read()).state, Submission.failed);
    remote.up = true;
    await Future.wait([local.sync(force: true), local.sync(force: true)]);
    final q = await read();
    expect(q.uploaded, isTrue);
    expect(q.id, saved.id);
    expect(
      (await remote.submit(q, null)).received,
      q.row['server_received_at'],
    );
    expect(await db.query('demo_receipts'), hasLength(1));
    await db.update('local_questions', {
      'server_received_at': '2020-01-01T00:00:00Z',
    });
    await local.sync();
    network = false;
    await local.sync();
    expect(
      (await read()).replies.single['response_text'],
      lookupStrings(const Locale('te')).aiText,
    );
  });
  test(
    'expired upload lease, inaccessible photo and escalation lifecycle',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, v) => migrate(db, 0, v),
        ),
      );
      addTearDown(db.close);
      final remote = Centre(db)..up = true;
      final queue = QueueStore(
        db,
        remote,
        remote,
        DemoFarmer(),
        network: () async => true,
      );
      final q = await queue.save('Sample', 'hi', null);
      Future<Question> read() async => (await queue.list()).single;
      await db.update('local_questions', {
        'submission_status': 'syncing',
        'lease': 'stale',
        'retry_at': '2020-01-01T00:00:00Z',
        'photo_path': 'missing-${q.id}.jpg',
      });
      await queue.sync();
      expect((await read()).state, Submission.failed);
      expect((await read()).row['last_error'], 'photo');
      expect(await db.query('demo_receipts'), isEmpty);
      await db.update('local_questions', {'photo_path': null});
      await db.insert('demo_receipts', {
        'id': q.id,
        'received': utc(),
        'urgent': 1,
      });
      await queue.sync(force: true);
      expect((await read()).rank, Rank.high);
      await queue.sync();
      expect((await read()).review, Review.pending);
      await db.update('local_questions', {
        'server_received_at': '2020-01-01T00:00:00Z',
      });
      await queue.sync();
      expect((await read()).review, Review.responded);
      await queue.sync();
      expect((await read()).review, Review.resolved);
      expect((await read()).replies.single['response_language'], 'hi');
    },
  );
  test('priority order and expert response', () {
    final repo = DemoExperts();
    final first = repo.list().first;
    expect(first.id, 'FA-1054');
    expect(
      () => repo.update(first.id, Rank.low, Review.responded, ' '),
      throwsArgumentError,
    );
    repo.update(first.id, Rank.medium, Review.responded, 'Demo');
    expect(
      repo.list().firstWhere((q) => q.id == first.id).review,
      Review.responded,
    );
  });
  testWidgets('expert opens a priority case', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: theme(), home: const Expert()),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('View details').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Submit sample response'), findsOneWidget);
    final send = find.text('Submit sample response');
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Enter a sample response'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Sample response');
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('FA-1054 updated in this demo session'), findsOneWidget);
  });
}
