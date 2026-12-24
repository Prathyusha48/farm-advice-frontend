import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/web.dart' if (dart.library.io) '../data/mobile.dart';

final language = AsyncNotifierProvider<Language, String?>(Language.new);

class Language extends AsyncNotifier<String?> {
  @override
  Future<String?> build() => SharedPreferencesAsync().getString('language');
  Future<void> change(String code) async {
    await SharedPreferencesAsync().setString('language', code);
    state = AsyncData(code);
  }
}

final online = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  yield !(await c.checkConnectivity()).contains(ConnectivityResult.none);
  yield* c.onConnectivityChanged.map(
    (e) => !e.contains(ConnectivityResult.none),
  );
});
final store = FutureProvider((ref) => repository());
final history = FutureProvider(
  (ref) async => (await ref.watch(store.future)).list(),
);
final syncer = Provider((ref) => Syncer(ref));

class Syncer {
  final Ref ref;
  Syncer(this.ref);
  Future<void>? running;
  Future<void> run([bool force = false]) =>
      running ??= perform(force).whenComplete(() => running = null);
  Future<void> perform(bool force) async {
    try {
      await (await ref.read(store.future)).sync(force: force);
    } finally {
      ref.invalidate(history);
    }
  }
}

Future<void> background() => schedule();
