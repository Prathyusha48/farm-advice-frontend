import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui.dart';
import '../data/contracts.dart';
import '../data/expert_store.dart';
import '../data/expert_api.dart';
import 'tracking.dart';

String label(Enum e) => e == Review.notRequired
    ? 'No review required'
    : e == Review.inReview
    ? 'In review'
    : e.name[0].toUpperCase() + e.name.substring(1);
Widget priority(Rank rank) => tag(
  rank == Rank.high ? Icons.warning_rounded : Icons.flag_outlined,
  label(rank),
  [red, const Color(0xff92400e), green, ink][rank.index],
);

class Expert extends ConsumerStatefulWidget {
  final ExpertApi? api;
  final VoidCallback? signOut;
  const Expert({super.key, this.api, this.signOut});
  @override
  ConsumerState<Expert> createState() => _ExpertState();
}

class _ExpertState extends ConsumerState<Expert> {
  List<Question>? records;
  Timer? timer;
  int request = 0;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    if (widget.api != null) {
      refresh();
      timer = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    final seq = ++request;
    try {
      final result = await widget.api!.list();
      if (mounted && seq == request) {
        setState(() {
          records = result;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted && seq == request) setState(() => failed = true);
    }
  }

  int tab = 0;
  static const sections = ['Overview', 'Cases', 'Resolved cases', 'Settings'];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.forum_outlined,
    Icons.task_alt,
    Icons.settings_outlined,
  ];
  final filters = <String, String?>{};
  String query = '';
  void select(int i) => setState(() {
    tab = i;
    filters.clear();
    query = '';
  });
  Map<String, String> attributes(Question q) => {
    'Priority': label(q.rank),
    'Status': label(q.review),
    'Language': languages[q.language]!,
    'Crop': q.row['crop_type'] as String,
  };
  void inspect(Question q) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CaseEditor(q, (rank, status, answer, language) async {
        if (widget.api != null) {
          await widget.api!.save(q, rank, status, answer, language);
          if (!mounted) return;
          notice(context, '${q.row["case_id"]} saved');
          await refresh();
          return;
        }
        setState(
          () => ref.read(expertStore).update(q.id, rank, status, answer),
        );
        notice(context, '${q.id} updated in this demo session');
      }, api: widget.api),
    );
  }

  Widget record(Question q) => panel([
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        heading(q.row['case_id'] as String? ?? q.id, 16),
        priority(q.rank),
        tag(Icons.schedule, label(q.review), ink),
        Text(date(q.row['created_at'])),
      ],
    ),
    heading(q.body, 18),
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${q.row["farmer_id"]}   •   ${q.row["crop_type"]}   •   ${languages[q.language]}',
        ),
        TextButton.icon(
          onPressed: () => inspect(q),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('View details'),
        ),
      ],
    ),
  ]);
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 880;
    final live = widget.api != null;
    final all = live ? records ?? <Question>[] : ref.watch(expertStore).list();
    final open = all.where((q) => q.review != Review.resolved);
    final metrics = {
      'High priority': open.where((q) => q.rank == Rank.high).length,
      'Medium priority': open.where((q) => q.rank == Rank.medium).length,
      'Low priority': open.where((q) => q.rank == Rank.low).length,
      'Pending reviews': open.where((q) => q.review == Review.pending).length,
      'Resolved cases': all.length - open.length,
    };
    final shown = all
        .where(
          (q) =>
              (tab == 1 || (tab == 2) == (q.review == Review.resolved)) &&
              '${q.row["case_id"]} ${q.id} ${q.body}'.toLowerCase().contains(
                query,
              ) &&
              filters.entries.every(
                (f) => f.value == null || attributes(q)[f.key] == f.value,
              ),
        )
        .toList();
    final nav = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 22),
        tag(Icons.eco, 'FARM ADVICE'),
        const SizedBox(height: 32),
        for (int i = 0; i < sections.length; i++)
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: Icon(icons[i]),
            title: Text(sections[i]),
            selected: tab == i,
            selectedTileColor: mint,
            onTap: () {
              if (!wide) Navigator.pop(context);
              select(i);
            },
          ),
      ],
    );
    return Scaffold(
      appBar: wide ? null : AppBar(title: const Text('Farm Advice')),
      drawer: wide ? null : Drawer(child: nav),
      body: SafeArea(
        child: Row(
          children: [
            if (wide) Container(width: 242, color: Colors.white, child: nav),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: ListView(
                    padding: EdgeInsets.all(wide ? 36 : 16),
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 18,
                        children: [
                          if (live)
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                tag(Icons.badge_outlined, 'Expert workspace'),
                                TextButton.icon(
                                  onPressed: refresh,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Refresh'),
                                ),
                                TextButton(
                                  onPressed: widget.signOut,
                                  child: const Text('Sign out'),
                                ),
                              ],
                            )
                          else
                            tag(
                              Icons.badge_outlined,
                              'Expert workspace  /  Demo session',
                            ),
                          heading(sections[tab], 32),
                          if (failed)
                            const Text(
                              'Could not refresh cases. Check the connection and retry.',
                            ),
                          if (live && records == null)
                            if (!failed)
                              const LinearProgressIndicator()
                            else
                              const SizedBox.shrink()
                          else if (tab == 3 && live)
                            panel([
                              heading('Shared cases'),
                              const Text(
                                'Updates every 15 seconds. Drafts are private to experts. Reply in the farmer’s preferred language.',
                              ),
                            ])
                          else if (tab == 3)
                            panel([
                              heading('Demo data'),
                              const Text(
                                'Sample cotton cases only. Changes last until reload. This browser has no connection to mobile records or live advice.',
                              ),
                            ])
                          else ...[
                            if (tab == 0) ...[
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  for (final m in metrics.entries)
                                    SizedBox(
                                      width: 174,
                                      child: panel(
                                        [
                                          Text(m.key),
                                          heading(m.value.toString(), 30),
                                        ],
                                        color: m.key == 'High priority'
                                            ? const Color(0xffffeeee)
                                            : Colors.white,
                                      ),
                                    ),
                                ],
                              ),
                              heading('Active cases'),
                            ],
                            TextField(
                              key: ValueKey(tab),
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Search ID or question',
                              ),
                              onChanged: (v) => setState(
                                () => query = v.trim().toLowerCase(),
                              ),
                            ),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                for (final key in [
                                  'Priority',
                                  'Status',
                                  'Language',
                                  'Crop',
                                ])
                                  PopupMenuButton<String>(
                                    onSelected: (v) => setState(
                                      () => filters[key] = v.isEmpty ? null : v,
                                    ),
                                    itemBuilder: (_) => [
                                      PopupMenuItem(
                                        value: '',
                                        child: Text('All • $key'),
                                      ),
                                      for (final v
                                          in all
                                              .map((q) => attributes(q)[key]!)
                                              .toSet())
                                        PopupMenuItem(value: v, child: Text(v)),
                                    ],
                                    child: Chip(
                                      label: Text(filters[key] ?? key),
                                      avatar: const Icon(Icons.expand_more),
                                    ),
                                  ),
                              ],
                            ),
                            if (shown.isEmpty)
                              panel([
                                const Text(
                                  'No matching cases. Try changing your filters.',
                                ),
                              ]),
                            for (final q in shown) record(q),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CaseEditor extends StatefulWidget {
  final Question q;
  final Future<void> Function(Rank, Review, String, String) save;
  final ExpertApi? api;
  const CaseEditor(this.q, this.save, {super.key, this.api});
  @override
  State<CaseEditor> createState() => _CaseEditorState();
}

class _CaseEditorState extends State<CaseEditor> {
  late Rank rank = widget.q.rank;
  late String response = widget.q.row['response'] as String;
  bool invalid = false;
  late String language =
      widget.q.row['response_language'] as String? ?? widget.q.language;
  late final Future<Uint8List>? image = widget.api?.photo(widget.q.id);
  bool saving = false;
  String? error;
  Future<void> commit(Review status) async {
    if (saving) return;
    if ((status == Review.responded ||
            (widget.api != null && status == Review.resolved)) &&
        response.trim().isEmpty) {
      setState(() => invalid = true);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save(rank, status, response, language);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e is DioException && e.response?.statusCode == 409
              ? 'Case changed. Close and reopen the latest version.'
              : 'Save failed. Your edits are still here. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    final live = widget.api != null;
    final ai = q.row['ai'] as Map?;
    final contextData = q.row['expert_context'] as Map?;
    final closed = live && q.review == Review.resolved;
    return AlertDialog(
      scrollable: true,
      title: heading('${q.row["case_id"] ?? q.id}   •   ${label(q.review)}'),
      content: SizedBox(
        width: 570,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text(
              '${q.row["farmer_id"]}  •  Cotton  •  ${languages[q.language]}  •  ${date(q.row["created_at"])}',
            ),
            heading(q.body, 18),
            if (live) SelectableText('Reference  ${q.id}'),
            if (live && contextData != null) ...[
              heading(contextData['label'], 16),
              for (final entry in (contextData['fields'] as Map).entries)
                SelectableText(
                  '${entry.key.toString().replaceAll("_", " ")}  ·  ${entry.value}',
                ),
              if ((contextData['missing'] as List).isNotEmpty)
                Text(
                  'Clarify  ·  ${(contextData["missing"] as List).join(", ").replaceAll("_", " ")}',
                ),
              Text(
                'Evidence  ·  ${(contextData["findings"] as List).join(", ")}',
              ),
              Text('Photo  ·  ${contextData["photo"]}'),
              Text(date(contextData["generated_at"])),
            ] else if (live && ai != null)
              const Text('Expert context pending'),
            if (live && ai != null) ...[
              heading('AI first advice', 16),
              Text(
                '${ai["state"]} · grounding ${ai["grounding"] ?? "pending"} · ${ai["safety"]} · ${ai["delivery"]}',
              ),
              if (ai['reason'] != null) Text(ai['reason']),
              if (ai['advice'] != null) SelectableText(ai['advice']),
              for (final ref in ai['sources'])
                SelectableText(
                  '${ref["title"]} · ${ref["version"]} · ${ref["organisation"]}\n${ref["source"]}\n${ref["chunk"]}',
                ),
              ExpansionTile(
                title: const Text('Processing and delivery times'),
                children: [
                  ListTile(
                    title: const Text('Server received'),
                    subtitle: Text(q.row['server_received_at'] as String),
                  ),
                  for (final field in ai.entries)
                    if (field.value != null && field.key.endsWith('_at'))
                      ListTile(
                        title: Text(field.key.replaceAll('_', ' ')),
                        subtitle: Text(field.value),
                      ),
                  for (final metric in ai['metrics'].entries)
                    if (metric.value != null)
                      ListTile(
                        title: Text(metric.key.replaceAll('_', ' ')),
                        trailing: Text(metric.value.toString()),
                      ),
                ],
              ),
            ],
            if (live && (q.row['previous'] as List? ?? []).isNotEmpty)
              ExpansionTile(
                title: const Text('Published responses'),
                children: [
                  for (final v in q.row['previous'] as List)
                    ListTile(
                      title: SelectableText(v['response']),
                      subtitle: Text(
                        '${date(v["published_at"])} • ${languages[v["language"]]}',
                      ),
                    ),
                ],
              ),
            if (q.row['has_photo'] == true)
              FutureBuilder<Uint8List>(
                future: image,
                builder: (_, snapshot) => snapshot.hasError
                    ? const Text('Photo unavailable')
                    : snapshot.hasData
                    ? Image.memory(snapshot.requireData, height: 240)
                    : const LinearProgressIndicator(),
              ),
            if (q.photo != null) picture(context, q.photo!),
            if (!live)
              panel([
                tag(Icons.auto_awesome, 'Sample AI • Unverified'),
                const Text(
                  'No treatment recommendation. No approved sources supplied.',
                ),
                const Text(
                  'Escalation reason • Predefined expert review example',
                ),
              ], color: mint),
            Wrap(
              spacing: 8,
              children: [
                for (final r in Rank.values)
                  ChoiceChip(
                    label: Text(label(r)),
                    selected: r == rank,
                    onSelected: closed || saving
                        ? null
                        : (_) => setState(() => rank = r),
                  ),
              ],
            ),
            if (live)
              DropdownButtonFormField<String>(
                initialValue: language,
                decoration: const InputDecoration(
                  labelText: 'Response language',
                ),
                items: [
                  for (final item in languages.entries)
                    DropdownMenuItem(value: item.key, child: Text(item.value)),
                ],
                onChanged: closed || saving
                    ? null
                    : (value) => setState(() => language = value!),
              ),
            TextFormField(
              readOnly: closed || saving,
              initialValue: response,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: live ? 'Expert response' : 'Sample expert advice',
                errorText: invalid
                    ? live
                          ? 'Enter a response'
                          : 'Enter a sample response'
                    : null,
              ),
              onChanged: (v) => response = v,
            ),
            if (error != null) Text(error!, style: const TextStyle(color: red)),
            if (saving)
              const LinearProgressIndicator()
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!closed && (!live || q.review != Review.responded))
                    OutlinedButton(
                      onPressed: () => commit(
                        q.review == Review.notRequired
                            ? Review.pending
                            : q.review,
                      ),
                      child: Text(
                        live ? 'Save draft and priority' : 'Save changes',
                      ),
                    ),
                  if (q.review != Review.resolved) ...[
                    if (!live || q.review != Review.responded)
                      OutlinedButton(
                        onPressed: () => commit(Review.inReview),
                        child: const Text('Mark in review'),
                      ),
                    OutlinedButton(
                      onPressed: () => commit(Review.resolved),
                      child: Text(live ? 'Send and resolve' : 'Resolve'),
                    ),
                    FilledButton(
                      onPressed: () => commit(Review.responded),
                      child: Text(
                        live ? 'Send response' : 'Submit sample response',
                      ),
                    ),
                  ],
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
