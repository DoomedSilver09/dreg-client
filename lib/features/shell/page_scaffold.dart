import 'package:material_ui/material_ui.dart';

import 'banners.dart';

/// Scaffold for every top-level page: app bar, global banners (update
/// available, demo mode) right below it, then the page body.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    floatingActionButton: floatingActionButton,
    body: Column(
      children: [
        const AppBanners(),
        Expanded(child: body),
      ],
    ),
  );
}
