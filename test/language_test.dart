import 'dart:convert';
import 'dart:io';

import 'package:farm_advice/app/state.dart';
import 'package:farm_advice/core/ui.dart';
import 'package:farm_advice/main.dart';
import 'package:farm_advice/features/language.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'farmer_test.dart' show Local;

class MemoryLanguage extends Language {
  String? saved;
  @override
  Future<String?> build() async => saved;
  @override
  Future<void> change(String code) async {
    saved = code;
    state = AsyncData(code);
  }
}

void main() {
  test(
    'farmer catalogs have identical keys and translated interface strings',
    () {
      Map<String, dynamic> catalog(String code) =>
          jsonDecode(File('lib/l10n/app_$code.arb').readAsStringSync());
      final english = catalog('en');
      for (final code in ['hi', 'te']) {
        final entries = catalog(code);
        expect(entries.keys.toSet(), english.keys.toSet());
        for (final key in english.keys.where(
          (k) => !k.startsWith('@') && k != 'languageCard',
        )) {
          expect(entries[key], isNot(english[key]), reason: '$code $key');
          expect(
            entries[key],
            isNot(matches(RegExp('[A-Za-z]'))),
            reason: '$code $key',
          );
        }
      }
    },
  );
  testWidgets(
    'offline onboarding, Home switch, Settings and pending submission language',
    (tester) async {
      final prefs = MemoryLanguage();
      final local = Local()..fail = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            language.overrideWith(() => prefs),
            store.overrideWith((_) async => local),
            online.overrideWith((_) => Stream.value(false)),
          ],
          child: Consumer(
            builder: (_, ref, _) => MaterialApp.router(
              routerConfig: router,
              theme: theme(),
              locale: Locale(ref.watch(language).asData?.value ?? 'en'),
              supportedLocales: Strings.supportedLocales,
              localizationsDelegates: Strings.localizationsDelegates,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final te = lookupStrings(const Locale('te')),
          hi = lookupStrings(const Locale('hi')),
          en = lookupStrings(const Locale('en'));
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byWidgetPredicate((w) => w is FilledButton),
            )
            .onPressed,
        isNull,
      );
      for (final s in [en, hi, te]) {
        expect(find.text(s.choose), findsOneWidget);
        expect(find.text(s.languageCard), findsOneWidget);
        await tap(find.text(s.languageCard));
        expect(find.text(s.nextStep), findsOneWidget);
      }
      await tap(find.text(te.nextStep));
      expect(find.text(te.hello), findsOneWidget);
      await tap(find.text(te.ask));
      await tester.enterText(find.byType(TextField), 'పత్తి రంగు');
      await tap(find.text(te.submit));
      expect(find.text(te.saved), findsOneWidget);
      await tap(find.text(te.home));
      await tap(find.byType(HomeLanguageButton));
      await tap(find.text(languages['hi']!));
      expect(prefs.saved, 'hi');
      expect(find.text(hi.hello), findsOneWidget);
      expect(find.text(hi.savedOffline), findsOneWidget);
      expect(find.text('పత్తి రంగు'), findsOneWidget);
      await tap(find.text(hi.settings));
      await tap(find.text(languages['hi']!));
      await tap(find.text(en.languageCard));
      await tap(find.text(en.nextStep));
      expect(find.text(en.hello), findsOneWidget);
      expect(local.items.single.toDto()['preferred_language'], 'te');
      expect(local.items.single.body, 'పత్తి రంగు');
    },
  );
}
