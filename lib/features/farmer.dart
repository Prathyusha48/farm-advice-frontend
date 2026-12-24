import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/state.dart';
import '../app/config.dart';
import '../core/ui.dart';
import '../data/contracts.dart';
import 'ask.dart';
import 'language.dart';
import 'tracking.dart';

class Farmer extends ConsumerStatefulWidget {
  final String route;
  final String? id;
  const Farmer(this.route, this.id, {super.key});
  @override
  ConsumerState<Farmer> createState() => _FarmerState();
}

class _FarmerState extends ConsumerState<Farmer> {
  int filter = 0;
  Future<void> retry() async {
    try {
      await ref.read(syncer).run(true);
      if (mounted) notice(context, context.s.done);
    } catch (_) {
      if (mounted) notice(context, context.s.error);
    }
  }

  bool matches(Question q) => switch (filter) {
    1 => !q.uploaded || q.ai == Ai.processing || q.ai == Ai.queued,
    2 => q.replies.isNotEmpty,
    3 => q.review != Review.notRequired && q.review != Review.resolved,
    4 => q.review == Review.resolved,
    _ => true,
  };
  @override
  Widget build(BuildContext context) {
    final s = context.s, route = widget.route;
    final titles = {
      'home': s.titleApp,
      'history': s.history,
      'settings': s.settings,
      'ask': s.ask,
      'question': s.details,
      'saved': s.titleApp,
    };
    final index = titles.keys.toList().indexOf(route);
    final net = ref.watch(online).asData?.value == true;
    final lang = languages[s.localeName]!;
    final signal = tag(
      net ? Icons.wifi : Icons.wifi_off,
      net ? s.online : s.offline,
    );
    Widget content(List<Question> items) {
      final visible = route == 'home' ? items.take(3) : items.where(matches);
      final filters = [
        s.all,
        s.pending,
        s.available,
        s.expertReview,
        s.resolved,
      ];
      final q = items.where((q) => q.id == widget.id).firstOrNull;
      return RefreshIndicator(
        onRefresh: retry,
        child: page([
          if (!net) offline(s),
          if (route == 'home') ...[
            panel([
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [signal, tag(Icons.translate, lang)],
              ),
              heading(s.hello, 26),
              Text(s.hint),
              action(
                s.ask,
                Icons.add_comment_outlined,
                () => context.push('/ask'),
              ),
            ], color: mint),
            OutlinedButton.icon(
              onPressed: () => context.go('/history'),
              icon: const Icon(Icons.forum_outlined),
              label: Text(s.history),
            ),
            heading(s.recent),
          ],
          if (route == 'history')
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < filters.length; i++)
                  ChoiceChip(
                    label: Text(filters[i]),
                    selected: filter == i,
                    onSelected: (_) => setState(() => filter = i),
                  ),
              ],
            ),
          if (index < 2) ...[
            if (visible.isEmpty) panel([tag(Icons.inbox_outlined, s.empty)]),
            for (final item in visible) summary(context, item, net, retry),
          ],
          if (route == 'settings') ...[
            panel([
              heading(s.language),
              OutlinedButton.icon(
                onPressed: () => context.push('/language'),
                icon: const Icon(Icons.language),
                label: Text(lang),
              ),
            ]),
            panel([
              heading(s.network),
              signal,
              Text(
                '${s.pending}  •  ${items.where((q) => !q.uploaded).length}',
              ),
              action(s.sync, Icons.sync, net ? retry : null),
            ]),
            panel([
              heading(s.about),
              Text(Config.mock ? s.demo : s.expertService),
            ]),
          ],
          if (index >= 4) ...[
            if (q == null)
              Text(s.empty)
            else if (route == 'saved')
              ...confirmation(context, q, net, retry)
            else
              ...details(context, q, net, retry),
          ],
        ]),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: index == 0 ? const Icon(Icons.eco, color: green) : null,
        titleSpacing: index == 0 ? 4 : null,
        title: Text(titles[route]!),
        actions: index == 0 ? const [HomeLanguageButton()] : null,
      ),
      bottomNavigationBar: index > 2
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) =>
                  context.go('/${titles.keys.elementAt(i)}'),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  label: s.home,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.forum_outlined),
                  label: s.history,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined),
                  label: s.settings,
                ),
              ],
            ),
      body: route == 'ask'
          ? const Ask()
          : ref
                .watch(history)
                .when(
                  skipLoadingOnReload: true,
                  data: content,
                  error: (_, _) =>
                      failure(context, () => ref.invalidate(history)),
                  loading: busy,
                ),
    );
  }
}
