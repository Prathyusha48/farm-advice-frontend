import 'dart:async';

import 'package:intl/date_symbol_data_local.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app/state.dart';
import 'app/config.dart';
import 'features/expert_login.dart';
import 'core/ui.dart';
import 'features/expert.dart';
import 'features/farmer.dart';
import 'features/language.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  runApp(const ProviderScope(child: FarmApp()));
}

final router = GoRouter(
  routes: [
    if (kIsWeb)
      GoRoute(
        path: '/expert',
        builder: (_, _) => Config.mock ? const Expert() : const ExpertLogin(),
      ),
    GoRoute(
      path: '/',
      redirect: (_, _) => kIsWeb ? '/expert' : null,
      builder: (_, _) => const Splash(),
    ),
    if (!kIsWeb) ...[
      GoRoute(path: '/language', builder: (_, _) => const Choose()),
      for (final path in [
        'home',
        'history',
        'settings',
        'ask',
        'saved/:id',
        'question/:id',
      ])
        GoRoute(
          path: '/$path',
          builder: (_, state) =>
              Farmer(path.split('/').first, state.pathParameters['id']),
        ),
    ],
  ],
);

class FarmApp extends ConsumerStatefulWidget {
  const FarmApp({super.key});
  @override
  ConsumerState<FarmApp> createState() => _FarmAppState();
}

class _FarmAppState extends ConsumerState<FarmApp> {
  Timer? timer;
  AppLifecycleListener? listener;
  Future<void> scheduleAfterMigration() async {
    // A new periodic worker can start immediately in a second Flutter engine.
    // Let the foreground engine finish creating the schema first.
    await ref.read(store.future);
    if (mounted) await background();
  }

  void update([bool force = false]) async {
    try {
      await ref.read(syncer).run(force);
    } catch (e) {
      debugPrint('Sync ${e.runtimeType}');
    }
  }

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      scheduleAfterMigration().catchError(
        (Object e) => debugPrint('Background scheduling ${e.runtimeType}'),
      );
      listener = AppLifecycleListener(onResume: () => update());
      timer = Timer.periodic(const Duration(seconds: 3), (_) {
        final items = ref.read(history).asData?.value;
        if (items != null && items.any((q) => !q.uploaded || q.active)) {
          update();
        }
      });
      update();
    }
  }

  @override
  void dispose() {
    listener?.dispose();
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      ref.listen(language, (_, next) {
        if (next.asData?.value != null) update();
      });
      ref.listen(online, (before, next) {
        if (next.asData?.value == true) update(before?.asData?.value == false);
      });
    }
    return MaterialApp.router(
      onGenerateTitle: (context) => context.s.titleApp,
      debugShowCheckedModeBanner: false,
      theme: theme(),
      routerConfig: router,
      locale: Locale(kIsWeb ? 'en' : ref.watch(language).asData?.value ?? 'en'),
      supportedLocales: Strings.supportedLocales,
      localizationsDelegates: Strings.localizationsDelegates,
    );
  }
}

class Splash extends ConsumerWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(language);
    if (state.hasError) {
      return Scaffold(body: failure(context, () => ref.invalidate(language)));
    }
    if (state.hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go(
            languages.containsKey(state.requireValue) ? '/home' : '/language',
          );
        }
      });
    }
    return Scaffold(
      backgroundColor: mint,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.eco, size: 90, color: green),
            heading(context.s.titleApp, 32),
          ],
        ),
      ),
    );
  }
}
