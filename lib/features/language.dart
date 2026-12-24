import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/state.dart';
import '../core/ui.dart';

class LanguageCards extends StatelessWidget {
  const LanguageCards({
    super.key,
    required this.selected,
    required this.onChanged,
    this.bilingual = false,
  });
  final String? selected;
  final ValueChanged<String>? onChanged;
  final bool bilingual;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 12,
    children: [
      for (final entry in languages.entries)
        Material(
          color: selected == entry.key ? mint : Colors.white,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: selected == entry.key ? green : const Color(0xffdce5db),
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            title: heading(
              bilingual
                  ? lookupStrings(Locale(entry.key)).languageCard
                  : entry.value,
              20,
            ),
            trailing: Icon(
              selected == entry.key
                  ? Icons.check_circle
                  : Icons.circle_outlined,
              color: green,
            ),
            selected: selected == entry.key,
            onTap: onChanged == null ? null : () => onChanged!(entry.key),
          ),
        ),
    ],
  );
}

class Choose extends ConsumerStatefulWidget {
  const Choose({super.key});
  @override
  ConsumerState<Choose> createState() => _ChooseState();
}

class _ChooseState extends ConsumerState<Choose> {
  late String? code = ref.read(language).asData?.value;
  bool saving = false;

  Future<void> continueWith(String choice) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await ref.read(language.notifier).change(choice);
      if (mounted) context.go('/home');
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      notice(context, lookupStrings(Locale(choice)).saveError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = languages.containsKey(code) ? code : null;
    final s = selected == null ? context.s : lookupStrings(Locale(selected));
    return Scaffold(
      appBar: Navigator.canPop(context) ? AppBar() : null,
      body: SafeArea(
        child: page([
          const Icon(Icons.eco_rounded, size: 58, color: green),
          Center(child: heading(s.titleApp, 28)),
          Semantics(
            header: true,
            child: Column(
              spacing: 6,
              children: [
                for (final key in languages.keys)
                  Text(
                    lookupStrings(Locale(key)).choose,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 20,
                    ),
                  ),
              ],
            ),
          ),
          LanguageCards(
            selected: selected,
            bilingual: true,
            onChanged: saving ? null : (value) => setState(() => code = value),
          ),
          FilledButton.icon(
            onPressed: selected == null || saving
                ? null
                : () => continueWith(selected),
            icon: const Icon(Icons.arrow_forward),
            label: Text(s.nextStep, style: const TextStyle(fontSize: 18)),
          ),
        ]),
      ),
    );
  }
}

class HomeLanguageButton extends ConsumerWidget {
  const HomeLanguageButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    return TextButton.icon(
      icon: const Icon(Icons.language),
      label: Text(languages[s.localeName]!),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: () async {
        final choice = await showModalBottomSheet<String>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          builder: (sheet) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  heading(s.choose),
                  LanguageCards(
                    selected: s.localeName,
                    onChanged: (value) => Navigator.pop(sheet, value),
                  ),
                ],
              ),
            ),
          ),
        );
        if (!context.mounted || choice == null || choice == s.localeName) {
          return;
        }
        try {
          await ref.read(language.notifier).change(choice);
        } catch (_) {
          if (context.mounted) notice(context, s.saveError);
        }
      },
    );
  }
}
