import 'package:material_ui/material_ui.dart';

import '../app/config.dart';
import '../core/ui.dart';
import '../data/expert_api.dart';
import 'expert.dart';

class ExpertLogin extends StatefulWidget {
  const ExpertLogin({super.key});
  @override
  State<ExpertLogin> createState() => _ExpertLoginState();
}

class _ExpertLoginState extends State<ExpertLogin> {
  final keyField = TextEditingController();
  ExpertApi? api;
  bool waiting = false;
  String? error;
  @override
  void dispose() {
    keyField.dispose();
    api?.client.close(force: true);
    super.dispose();
  }

  Future<void> login() async {
    if (waiting) return;
    setState(() {
      waiting = true;
      error = null;
    });
    final candidate = ExpertApi(Config.webEndpoint, keyField.text.trim());
    try {
      await candidate.list();
      if (!mounted) return;
      keyField.clear();
      setState(() => api = candidate);
    } catch (_) {
      candidate.client.close();
      if (mounted) {
        setState(() => error = 'Check the access key and server connection.');
      }
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (api != null) {
      return Expert(
        api: api,
        signOut: () {
          api!.client.close(force: true);
          setState(() => api = null);
        },
      );
    }
    return Scaffold(
      body: SafeArea(
        child: page([
          const SizedBox(height: 45),
          tag(Icons.eco, 'FARM ADVICE'),
          heading('Expert sign in', 30),
          panel([
            TextField(
              controller: keyField,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Expert access key',
                errorText: error,
              ),
              onSubmitted: (_) => login(),
            ),
            if (waiting)
              const LinearProgressIndicator()
            else
              action('Open dashboard', Icons.login, login),
          ]),
        ]),
      ),
    );
  }
}
