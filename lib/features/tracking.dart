import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';

import '../core/ui.dart';
import '../app/config.dart';
import '../data/contracts.dart';

Widget offline(Strings s) => panel([
  tag(Icons.cloud_off, s.banner, const Color(0xff92400e)),
], color: const Color(0xfffff7df));
Widget picture(BuildContext c, String path, {double height = 190}) =>
    FutureBuilder(
      future: XFile(path).readAsBytes(),
      builder: (context, data) {
        Widget bad() =>
            Icon(Icons.broken_image_outlined, semanticLabel: c.s.photoIssue);
        if (data.hasError) return bad();
        if (!data.hasData) return busy();
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.memory(
            data.requireData,
            height: height,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => bad(),
          ),
        );
      },
    );
Widget status(Strings s, Question q, bool online) {
  if (!q.uploaded) {
    return switch (q.state) {
      Submission.failed => tag(Icons.error_outline, s.failed, red),
      Submission.syncing => tag(Icons.sync, s.sending, Colors.blue.shade800),
      _ => tag(Icons.cloud_off, online ? s.waiting : s.savedOffline),
    };
  }
  return switch (q.review) {
    Review.resolved => tag(Icons.task_alt, s.resolved),
    Review.responded => tag(Icons.mark_chat_read, s.responded),
    Review.pending || Review.inReview => tag(
      Icons.person_search,
      s.review,
      const Color(0xff92400e),
    ),
    _ => switch (q.ai) {
      Ai.completed => tag(Icons.chat, s.available),
      Ai.processing => tag(Icons.hourglass_top, s.preparing),
      _ => tag(Icons.cloud_done, s.sent),
    },
  };
}

Widget summary(
  BuildContext c,
  Question q,
  bool online,
  VoidCallback retry, {
  bool full = false,
}) {
  final s = c.s;
  return panel([
    Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        status(s, q, online),
        if (q.live && q.rank == Rank.unassigned)
          tag(Icons.flag_outlined, s.unassigned, ink),
        if (q.uploaded && !q.live) tag(Icons.history, s.demoCase, ink),
        if (q.rank != Rank.unassigned)
          tag(
            Icons.flag,
            [s.high, s.medium, s.low][q.rank.index],
            q.rank == Rank.high ? red : ink,
          ),
      ],
    ),
    if (full && q.photo != null) picture(c, q.photo!),
    Row(
      children: [
        if (!full && q.photo != null)
          SizedBox(
            width: 72,
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: picture(c, q.photo!, height: 60),
            ),
          ),
        Expanded(
          child: Text(
            q.body,
            maxLines: full ? null : 2,
            overflow: full ? null : TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
    Text('${s.cotton}  •  ${date(q.row["created_at"], s.localeName)}'),
    if (q.live) SelectableText('${s.caseNumber}  ${q.row["server_case_id"]}'),
    SelectableText(
      '${s.reference}  ${q.id}',
      style: const TextStyle(fontSize: 13),
    ),
    if (q.row['last_error'] == 'photo') Text(s.photoIssue),
    if (q.state == Submission.failed)
      OutlinedButton(onPressed: online ? retry : null, child: Text(s.retry)),
    if (!full)
      TextButton(
        onPressed: () => c.push('/question/${q.id}'),
        child: tag(Icons.arrow_forward, s.details),
      ),
  ]);
}

List<Widget> details(
  BuildContext c,
  Question q,
  bool online,
  VoidCallback retry,
) {
  final s = c.s;
  final expert = q.review != Review.notRequired;
  Widget step(String title, Object? timestamp) => tag(
    Icons.check_circle_outline,
    '$title  •  ${date(timestamp, s.localeName)}',
  );
  Widget answer(bool human) {
    final reply = q.replies
        .where((r) => r['response_type'] == (human ? 'Expert' : 'AI'))
        .firstOrNull;
    return panel([
      tag(human ? Icons.person : Icons.auto_awesome, human ? s.expert : s.ai),
      if (reply == null)
        Text(
          q.live && !human
              ? (q.ai == Ai.processing || q.ai == Ai.queued
                    ? s.preparing
                    : q.review == Review.resolved ||
                          q.review == Review.responded
                    ? s.noFirstAdvice
                    : s.withheld)
              : q.live
              ? s.review
              : expert
              ? s.escalated
              : s.pending,
        )
      else ...[
        if (reply['is_mock'] != 0)
          Text(s.sample, style: const TextStyle(fontWeight: FontWeight.bold))
        else
          Text(languages[reply['response_language']] ?? ''),
        if (q.live) Text(date(reply['created_at'], s.localeName)),
        Text(reply['response_text'] as String),
        if (q.live && human) ...[
          tag(Icons.verified, s.verified),
          if (q.replies.any((r) => r['response_type'] == 'AI'))
            Text(s.precedence),
        ],
      ],
      if (!human && (reply != null || !q.live)) ...[
        heading(s.sources, 16),
        if (!q.live)
          Text(s.none)
        else
          for (final ref in jsonDecode(reply!['source_references'] as String))
            SelectableText(
              '${ref["title"]} · ${ref["version"]}\n${ref["organisation"]} · ${ref["source"]} · ${ref["chunk"]}',
            ),
      ],
    ], color: human ? mint : Colors.white);
  }

  return [
    summary(c, q, online, retry, full: true),
    panel([
      heading(s.timeline),
      step(s.saved, q.row['created_at']),
      if (q.uploaded)
        step(
          q.live ? s.centreReceived : s.received,
          q.row['server_received_at'],
        ),
      if (expert && !q.live) tag(Icons.person_search, s.escalated),
      if (q.live && q.replies.isEmpty) tag(Icons.person_search, s.review),
      for (final r in q.replies)
        step(
          r['response_type'] == 'AI' ? s.available : s.responded,
          r['received_at'],
        ),
      if (q.review == Review.resolved) step(s.resolved, q.row['updated_at']),
    ]),
    if (q.live && (q.ai == Ai.queued || q.ai == Ai.processing))
      tag(Icons.hourglass_top, s.preparing),
    if (q.live ||
        q.replies.any((r) => r["response_type"] == "AI") ||
        Config.mock ||
        (q.uploaded && !q.live))
      answer(false),
    if (expert || q.live) answer(true),
  ];
}

List<Widget> confirmation(
  BuildContext c,
  Question q,
  bool online,
  VoidCallback retry,
) {
  final s = c.s;
  return [
    panel([
      const Icon(Icons.check_circle, size: 62, color: green),
      heading(q.uploaded ? s.sentOk : s.saved),
      SelectableText('${s.reference}\n${q.id}'),
      status(s, q, online),
      if (!q.uploaded)
        Text(
          !online
              ? s.later
              : q.state == Submission.failed
              ? s.failed
              : s.sending,
        ),
      if (q.state == Submission.failed && online)
        TextButton(onPressed: retry, child: Text(s.retry)),
    ], color: mint),
    if (Config.mock) Text(s.demo),
    action(s.history, Icons.list, () => c.go('/history')),
    OutlinedButton(onPressed: () => c.go('/home'), child: Text(s.home)),
  ];
}
