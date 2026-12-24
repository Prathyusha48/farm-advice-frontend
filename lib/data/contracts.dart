import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

enum Submission { pending, syncing, synced, failed }

enum Ai { notStarted, queued, processing, completed, escalated, failed }

enum Review { notRequired, pending, inReview, responded, resolved }

enum Rank { high, medium, low, unassigned }

typedef RecordMap = Map<String, Object?>;
String utc() => DateTime.now().toUtc().toIso8601String();

class Question {
  final RecordMap row;
  final List<RecordMap> replies;
  Question(this.row, [this.replies = const []]);
  String get id => row['submission_id'] as String;
  String get body => row['question_text'] as String;
  String? get photo => row['photo_path'] as String?;
  String get language => row['preferred_language'] as String;
  Submission get state =>
      Submission.values.byName(row['submission_status'] as String);
  Ai get ai => Ai.values.byName(row['ai_status'] as String);
  Review get review => Review.values.byName(row['expert_status'] as String);
  Rank get rank =>
      Rank.values.byName(row['priority'] as String? ?? 'unassigned');
  bool get uploaded => state == Submission.synced;
  bool get live =>
      RegExp(r'^FA-[0-9]+$').hasMatch(row['server_case_id'] as String? ?? '');
  bool get active =>
      uploaded && review != Review.resolved && (live || ai != Ai.completed);
  RecordMap toDto() => {
    for (final k in [
      'submission_id',
      'farmer_id',
      'crop_type',
      'question_text',
      'preferred_language',
      'created_at',
    ])
      k: row[k],
  };
}

typedef Receipt = ({
  String caseId,
  String received,
  Rank priority,
  bool requiresExpert,
});
typedef Update = ({Ai ai, Review review, String? message, RecordMap? server});

abstract interface class FarmerRepository {
  String get farmerId;
}

class DemoFarmer implements FarmerRepository {
  @override
  String get farmerId => 'demo-01';
}

abstract interface class CaseRepository {
  Future<bool> reachable();
  Future<Receipt> submit(Question question, XFile? photo);
}

abstract interface class AdviceRepository {
  Future<Update> poll(Question question);
}

abstract interface class FarmApi
    implements AdviceRepository, CaseRepository, FarmerRepository {
  Dio get client;
}

abstract interface class LocalQuestionRepository {
  Future<List<Question>> list();
  Future<Question> save(String text, String language, XFile? photo);
  Future<void> sync({bool force = false});
}

abstract interface class ExpertRepository {
  List<Question> list();
  void update(String id, Rank rank, Review status, String response);
}
