import 'package:material_ui/material_ui.dart';

import '../../core/widgets/coming_soon.dart';
import '../../l10n/app_localizations.dart';

/// Sign-in with a real school account. Implemented in milestone 2.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).signIn)),
    body: const ComingSoon(icon: Icons.login),
  );
}
