import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/db/offline_data.dart';
import '../../core/platform.dart';
import '../auth/session.dart';
import 'messages_models.dart';
import 'messages_providers.dart';

/// Where an attachment is or will be kept: the app's private cache folder
/// (deleted with the offline data).
Future<File> attachmentFile(
  T Function<T>(ProviderListenable<T>) read,
  String accountId,
  Attachment a,
) async {
  final dir = await attachmentsDir(read(attachmentsRootProvider), accountId);
  return File(
    '${dir.path}${Platform.pathSeparator}'
    '${a.messageId}_${a.id}_${safeFileName(a.name)}',
  );
}

/// Downloads [a] unless it is already on the device.
Future<File> fetchAttachment(
  T Function<T>(ProviderListenable<T>) read,
  Attachment a,
) async {
  final session = read(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  final file = await attachmentFile(read, session.account.id, a);
  if (await file.exists() && await file.length() > 0) return file;
  final bytes = await MessagesApi(session.transport).download(a);
  await file.parent.create(recursive: true);
  // Write next to it first, so a broken download never looks complete.
  final part = File('${file.path}.part');
  await part.writeAsBytes(bytes, flush: true);
  return part.rename(file.path);
}

/// Opening, saving and sharing files: the system's job. Tests override it.
abstract class FileActions {
  /// Opens [file] in the app the system picks. False if none could.
  Future<bool> open(File file);

  /// Android: the share sheet (the user can save to Files, Drive …).
  /// Desktop: a copy in the Downloads folder, whose path is returned.
  Future<String?> saveOrShare(File file, String name);
}

class SystemFileActions implements FileActions {
  const SystemFileActions();

  @override
  Future<bool> open(File file) async {
    if (AppPlatform.isAndroid) {
      // Hands the file to other apps through open_filex's FileProvider.
      return (await OpenFilex.open(file.path)).type == ResultType.done;
    }
    // Desktop: the shell (ShellExecute / xdg-open), no command line.
    return launchUrl(Uri.file(file.path));
  }

  @override
  Future<String?> saveOrShare(File file, String name) async {
    if (!AppPlatform.isDesktop) {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], fileNameOverrides: [name]),
      );
      return null;
    }
    final downloads =
        await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
    final target = await _free(downloads, safeFileName(name));
    await file.copy(target.path);
    return target.path;
  }

  /// "name.pdf", or "name (2).pdf" if that exists.
  static Future<File> _free(Directory dir, String name) async {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    var candidate = File('${dir.path}${Platform.pathSeparator}$name');
    for (var i = 2; await candidate.exists(); i++) {
      candidate = File('${dir.path}${Platform.pathSeparator}$base ($i)$ext');
    }
    return candidate;
  }
}

final fileActionsProvider = Provider<FileActions>(
  (ref) => const SystemFileActions(),
);
