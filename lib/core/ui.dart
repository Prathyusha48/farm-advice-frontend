import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../l10n/strings.dart';
export '../l10n/strings.dart';

const green = Color(0xff166534),
    mint = Color(0xffdcfce7),
    ink = Color(0xff1f2937),
    red = Color(0xffb91c1c);
const languages = {'en': 'English', 'te': 'తెలుగు', 'hi': 'हिन्दी'};

extension Labels on BuildContext {
  Strings get s => Strings.of(this)!;
}

String date(Object? value, [String lang = 'en']) =>
    DateFormat.yMMMd(lang)
        .add_jm()
        .format(DateTime.parse(value as String).toLocal());
Widget heading(String text, [double size = 21]) => Text(
  text,
  style: TextStyle(color: ink, fontSize: size, fontWeight: FontWeight.w700),
);
Widget panel(List<Widget> children, {Color color = Colors.white}) => Container(
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xffe4e9df)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: children,
  ),
);
Widget tag(IconData icon, String label, [Color color = green]) => Wrap(
  crossAxisAlignment: WrapCrossAlignment.center,
  spacing: 7,
  children: [
    Icon(icon, color: color, size: 20),
    Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    ),
  ],
);
Widget action(String label, IconData icon, VoidCallback? tap) => FilledButton(
  onPressed: tap,
  child: Center(child: tag(icon, label, Colors.white)),
);
Widget page(List<Widget> children) => Center(
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 680),
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        Column(
          spacing: 16,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ],
    ),
  ),
);
void notice(BuildContext c, String text) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));
Widget busy() => Builder(
  builder: (context) => Center(
    child: CircularProgressIndicator(semanticsLabel: context.s.loading),
  ),
);
Widget failure(BuildContext c, VoidCallback retry) => Center(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(c.s.error),
      TextButton(onPressed: retry, child: Text(c.s.retry)),
    ],
  ),
);
ThemeData theme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: green,
    primary: green,
    secondary: const Color(0xff4d7c0f),
    surface: Colors.white,
  ),
  scaffoldBackgroundColor: const Color(0xfff7f9f4),
  inputDecorationTheme: const InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(48, 56),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  ),
);
