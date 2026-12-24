import 'package:farm_advice/app/state.dart';
import 'package:farm_advice/core/ui.dart';
import 'package:farm_advice/data/contracts.dart';
import 'package:farm_advice/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class Local implements LocalQuestionRepository {
  final items = <Question>[];
  bool fail = true;
  @override
  Future<List<Question>> list() async => items;
  @override
  Future<void> sync({bool force = false}) async {}
  @override
  Future<Question> save(String text, String language, XFile? photo) async {
    if (fail) throw StateError('disk full');
    final q = Question({
      'question_text': text,
      'preferred_language': language,
      'submission_id': 'demo-1',
      'submission_status': 'pending',
      'created_at': utc(),
      'ai_status': 'notStarted',
      'expert_status': 'notRequired',
    });
    items.add(q);
    return q;
  }
}

class English extends Language {
  @override
  Future<String?> build() async => 'en';
}

void main() {
  testWidgets('form validates, keeps failed draft, confirms one offline save', (
    tester,
  ) async {
    final local = Local();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          store.overrideWith((_) async => local),
          language.overrideWith(English.new),
          online.overrideWith((_) => Stream.value(false)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: theme(),
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String name) async {
      final target = find.text(name).first;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Ask a Question');
    await tap('Submit Question');
    expect(find.text('Please describe the problem.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Leaf colour');
    await tap('Submit Question');
    expect(local.items, isEmpty);
    expect(find.text('Leaf colour'), findsOneWidget);
    local.fail = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tap('Submit Question');
    expect(local.items, hasLength(1));
    expect(find.text('Saved on this device'), findsOneWidget);
    expect(find.text('Question sent successfully'), findsNothing);
    await tap('My Questions');
    expect(find.text('Leaf colour'), findsOneWidget);
  });
}
