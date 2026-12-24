import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';

import '../app/config.dart';
import '../app/state.dart';
import '../core/ui.dart';
import 'tracking.dart';

class Ask extends ConsumerStatefulWidget {
  const Ask({super.key});
  @override
  ConsumerState<Ask> createState() => _AskState();
}

class _AskState extends ConsumerState<Ask> {
  final text = TextEditingController();
  XFile? photo;
  bool saving = false, invalid = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> pick(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1920,
        imageQuality: 86,
      );
      if (file != null && mounted) setState(() => photo = file);
    } catch (_) {
      if (mounted) notice(context, context.s.photoIssue);
    }
  }

  Future<void> submit() async {
    if (saving) return;
    final body = text.text.trim(), s = context.s;
    if (body.isEmpty) {
      setState(() => invalid = true);
      return;
    }
    if (Config.requirePhoto && photo == null) {
      notice(context, s.photoIssue);
      return;
    }
    setState(() => saving = true);
    try {
      final repo = await ref.read(store.future);
      final q = await repo.save(body, s.localeName, photo);
      if (!mounted) return;
      ref.invalidate(history);
      context.replace('/saved/${q.id}');
      unawaited(ref.read(syncer).run().catchError((Object _) {}));
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        notice(context, s.saveError);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return PopScope(
      canPop: !saving,
      child: AbsorbPointer(
        absorbing: saving,
        child: page([
          if (ref.watch(online).asData?.value != true) offline(s),
          tag(Icons.grass, '${s.crop}  •  ${s.cotton}'),
          heading(s.problem),
          TextField(
            controller: text,
            minLines: 5,
            maxLines: 10,
            decoration: InputDecoration(
              labelText: s.ask,
              errorText: invalid ? s.requiredText : null,
            ),
            onChanged: (_) => setState(() => invalid = false),
          ),
          panel([
            heading(
              Config.requirePhoto ? '${s.photo.split('(').first} *' : s.photo,
              17,
            ),
            if (photo != null) ...[
              picture(context, photo!.path),
              TextButton(
                onPressed: () => setState(() => photo = null),
                child: Text(s.remove),
              ),
            ],
            Wrap(
              spacing: 8,
              children: [
                for (final source in ImageSource.values)
                  OutlinedButton.icon(
                    onPressed: () => pick(source),
                    icon: Icon(
                      source == ImageSource.camera
                          ? Icons.photo_camera
                          : Icons.image_outlined,
                    ),
                    label: Text(
                      source == ImageSource.camera ? s.camera : s.gallery,
                    ),
                  ),
              ],
            ),
          ]),
          if (saving) busy() else action(s.submit, Icons.send_rounded, submit),
          Text(s.hint),
        ]),
      ),
    );
  }
}
