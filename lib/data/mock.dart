import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite/sqflite.dart';

import '../app/config.dart';
import '../l10n/strings.dart';
import 'contracts.dart';

Future<bool> connected() async => !(await Connectivity().checkConnectivity())
    .contains(ConnectivityResult.none);

class MockCentre implements CaseRepository, AdviceRepository {
  final Database db;
  MockCentre(this.db);
  @override
  Future<bool> reachable() async => !Config.failure && await connected();
  @override
  Future<Receipt> submit(Question question, XFile? photo) async {
    if (photo != null) {
      await photo.openRead().first;
    }
    await Future<void>.delayed(Duration(milliseconds: Config.delay));
    if (Config.timeout) {
      throw TimeoutException('demo');
    }
    if (!await reachable()) {
      throw StateError('offline');
    }
    return db.transaction((tx) async {
      await tx.insert('demo_receipts', {
        'id': question.id,
        'received': utc(),
        'urgent': Config.urgent ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final r = (await tx.query(
        'demo_receipts',
        where: 'id=?',
        whereArgs: [question.id],
      )).single;
      final urgent = r['urgent'] == 1;
      return (
        caseId: 'FA-${question.id}',
        received: r['received'] as String,
        priority: urgent ? Rank.high : Rank.medium,
        requiresExpert: urgent,
      );
    });
  }

  @override
  Future<Update> poll(Question q) async {
    if (!await reachable()) {
      throw StateError('offline');
    }
    final age = DateTime.now()
        .difference(DateTime.parse(q.row['server_received_at'] as String))
        .inSeconds;
    final s = lookupStrings(Locale(q.language));
    if (q.row['requires_expert'] == 1) {
      final ready = age >= 12 && (!Config.slow || age >= 360);
      return (
        ai: Ai.escalated,
        server: null,
        review: ready
            ? (age >= 24 && q.review == Review.responded
                  ? Review.resolved
                  : Review.responded)
            : Review.pending,
        message: ready ? s.expertText : null,
      );
    }
    final ready = age >= (Config.slow ? 360 : 8);
    return (
      ai: ready ? Ai.completed : Ai.processing,
      server: null,
      review: Review.notRequired,
      message: ready ? s.aiText : null,
    );
  }
}
