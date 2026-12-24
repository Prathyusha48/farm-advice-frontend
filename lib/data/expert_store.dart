import 'contracts.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

final expertStore = Provider<ExpertRepository>((_) => DemoExperts());

class DemoExperts implements ExpertRepository {
  static const prompts = [
    'Leaves have turned pale near the field boundary.',
    'New holes appeared on several plants overnight.',
    'I see small insects under the leaves.',
    'Lower leaves are curling.',
    'There are brown spots on two rows.',
    'Why are the leaves changing colour?',
    'Several young plants are drooping.',
    'White marks appeared on the leaves.',
  ];
  final cases = <String, Question>{};
  DemoExperts() {
    for (int i = 0; i < prompts.length; i++) {
      final id = 'FA-${1048 + i}';
      cases[id] = Question({
        'submission_id': id,
        'farmer_id': 'Farmer ${20 + i}',
        'question_text': prompts[i],
        'crop_type': 'Cotton',
        'preferred_language': ['te', 'hi', 'en'][i % 3],
        'priority': Rank.values[[1, 0, 2, 3, 0, 1, 0, 2][i]].name,
        'expert_status':
            (i == 5
                    ? Review.resolved
                    : i == 3
                    ? Review.responded
                    : i == 2
                    ? Review.inReview
                    : Review.pending)
                .name,
        'response': i == 5 || i == 3 ? 'Sample review complete.' : '',
        'created_at': DateTime.now()
            .toUtc()
            .subtract(Duration(minutes: 14 + i * 17))
            .toIso8601String(),
      });
    }
  }
  @override
  List<Question> list() => cases.values.toList()
    ..sort((a, b) {
      final order = a.rank.index.compareTo(b.rank.index);
      return order != 0
          ? order
          : (a.row['created_at'] as String).compareTo(
              b.row['created_at'] as String,
            );
    });
  @override
  void update(String id, Rank rank, Review status, String response) {
    if (status == Review.responded && response.trim().isEmpty) {
      throw ArgumentError();
    }
    cases[id] = Question({
      ...cases[id]!.row,
      'priority': rank.name,
      'expert_status': status.name,
      'response': response.trim(),
    });
  }
}
