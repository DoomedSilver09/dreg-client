import 'package:material_ui/material_ui.dart';

import '../../core/widgets/coming_soon.dart';
import '../../l10n/app_localizations.dart';
import '../shell/page_scaffold.dart';

class CalculatorPage extends StatelessWidget {
  const CalculatorPage({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: AppLocalizations.of(context).navCalculator,
    body: const ComingSoon(icon: Icons.calculate_outlined),
  );
}
