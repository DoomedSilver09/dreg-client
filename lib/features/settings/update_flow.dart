import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/apk_updater.dart';
import '../../core/links.dart';
import '../../core/update_checker.dart';
import '../../l10n/app_localizations.dart';

/// The "Update" button: on Android downloads and installs inside the app,
/// elsewhere opens the release page (installer, zip, .deb or .rpm).
Future<void> startUpdate(
  BuildContext context,
  UpdateInfo info, {
  ApkUpdater? updater,
}) async {
  final u = updater ?? ApkUpdater();
  if (!u.canInstall(info)) return openLink(context, info.openUrl);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => UpdateDialog(info: info, updater: u),
  );
}

/// "Update" where the app installs it itself, "Download" elsewhere.
String updateLabel(AppLocalizations l10n, UpdateInfo info) =>
    ApkUpdater().canInstall(info) ? l10n.updateNow : l10n.updateDownload;

enum _Step { downloading, needsPermission, signatureMismatch, failed }

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.info, required this.updater});

  final UpdateInfo info;
  final ApkUpdater updater;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  final _cancel = CancelToken();
  _Step _step = _Step.downloading;
  double? _progress;
  File? _apk;

  @override
  void initState() {
    super.initState();
    _download();
  }

  @override
  void dispose() {
    if (!_cancel.isCancelled) _cancel.cancel();
    super.dispose();
  }

  Future<void> _download() async {
    setState(() {
      _step = _Step.downloading;
      _progress = null;
    });
    try {
      _apk = await widget.updater.download(
        widget.info,
        cancel: _cancel,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
    } on Object {
      if (mounted) setState(() => _step = _Step.failed);
      return;
    }
    await _install();
  }

  Future<void> _install() async {
    final apk = _apk;
    if (apk == null || !mounted) return;
    final r = await widget.updater.install(apk);
    if (!mounted) return;
    switch (r) {
      case ApkInstallResult.started:
        Navigator.of(context).pop();
      case ApkInstallResult.needsPermission:
        setState(() => _step = _Step.needsPermission);
      case ApkInstallResult.signatureMismatch:
        setState(() => _step = _Step.signatureMismatch);
      case ApkInstallResult.failed:
        setState(() => _step = _Step.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final close = TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(l10n.cancel),
    );
    final page = TextButton(
      onPressed: () => openLink(context, widget.info.pageUrl),
      child: Text(l10n.updateOpenPage),
    );
    return AlertDialog(
      key: const Key('update.dialog'),
      icon: const Icon(Icons.system_update),
      title: Text(l10n.updateTitle(widget.info.version)),
      content: switch (_step) {
        _Step.downloading => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.updateDownloading),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress),
            if (_progress case final p?) ...[
              const SizedBox(height: 8),
              Text('${(p * 100).round()} %', textAlign: TextAlign.end),
            ],
          ],
        ),
        _Step.needsPermission => Text(l10n.updateNeedsPermission),
        _Step.signatureMismatch => Text(l10n.updateSignatureMismatch),
        _Step.failed => Text(l10n.updateFailed),
      },
      actions: switch (_step) {
        _Step.downloading => [close],
        _Step.needsPermission => [
          close,
          FilledButton(onPressed: _install, child: Text(l10n.updateInstall)),
        ],
        _Step.signatureMismatch => [close, page],
        _Step.failed => [
          close,
          page,
          FilledButton(onPressed: _download, child: Text(l10n.retry)),
        ],
      },
    );
  }
}
