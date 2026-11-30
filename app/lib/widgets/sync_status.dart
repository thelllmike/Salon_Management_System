import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart' show toSalon;
import '../core/format.dart';
import '../core/offline/store.dart';
import '../core/offline/sync.dart';
import 'common.dart';

String _ago(DateTime? t) {
  if (t == null) return 'never';
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${fDate(toSalon(t))} ${hm(toSalon(t))}';
}

String _when(DateTime t) {
  final d = t.difference(DateTime.now());
  if (d.inSeconds <= 60) return 'in under a minute';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 24) return 'at ${hm(toSalon(t))}';
  return '${fDate(toSalon(t))} ${hm(toSalon(t))}';
}

/// Small status chip for the title bar. Opens the sync panel.
class SyncChip extends StatelessWidget {
  const SyncChip({super.key, this.compact = false});

  /// Icon only (narrow windows).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final sync = Sync.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final (icon, text, tone) = switch (sync) {
          Sync(failed: > 0) => (FluentIcons.warning, '${sync.failed} not saved', 'error'),
          Sync(syncing: true) => (FluentIcons.sync, 'Syncing…', 'accent'),
          Sync(online: false) => (FluentIcons.cloud_not_synced, sync.waiting > 0 ? 'Offline · ${sync.waiting} waiting' : 'Offline', 'warning'),
          Sync(waiting: > 0) => (FluentIcons.cloud_upload, '${sync.waiting} waiting', 'warning'),
          _ => (FluentIcons.cloud, 'Saved', 'success'),
        };
        final (fg, bg) = pal.tone(tone);
        return Tooltip(
          message: compact ? '$text · Offline and sync' : 'Offline and sync',
          child: HoverButton(
            onPressed: () => showSyncPanel(context),
            builder: (context, st) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: st.isHovered ? bg.withValues(alpha: 1) : bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 12, color: fg),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Strip under the title bar while the computer is offline.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final sync = Sync.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (sync.online) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          color: pal.warningSoft,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            'Offline. Showing the copy saved on this computer (last connected ${_ago(sync.lastServerContact)}). '
            'New changes are kept here and sent when the internet is back.',
            style: TextStyle(color: pal.warning, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        );
      },
    );
  }
}

Future<void> showSyncPanel(BuildContext context) => showDialog(
      context: context,
      builder: (c) => ContentDialog(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        title: const Text('Offline and sync'),
        content: const SingleChildScrollView(child: SyncPanel()),
        actions: [Button(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
      ),
    );

/// Interval setting, status, "Sync now" and the list of waiting changes.
class SyncPanel extends StatelessWidget {
  const SyncPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = Sync.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final items = sync.mine.reversed.toList();
        final next = sync.nextSync;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(
            'The app keeps working without internet. Screens you have opened are saved on this computer, '
            'and new customers, bookings, bills and payments are kept here until they are sent to the server.',
            style: tCaption,
          ),
          const SizedBox(height: 12),
          Pick<SyncEvery>(
            label: 'Send changes to the server',
            value: sync.every,
            items: {for (final e in SyncEvery.values) e: e == SyncEvery.instant ? '${e.label} (recommended)' : e.label},
            onChanged: (v) {
              if (v != null) sync.setEvery(v);
            },
          ),
          const SizedBox(height: 6),
          Text(
            sync.every == SyncEvery.instant
                ? 'Changes go to the server as soon as they are made. Without internet they wait here and are sent automatically when the connection is back.'
                : 'Changes wait on this computer and are sent ${sync.every.label.toLowerCase()}. '
                    'Other computers and the owner see them only after that, and booking clashes or low stock '
                    'are checked by the server only when they are sent.',
            style: tCaption,
          ),
          const SizedBox(height: 16),
          KV('Connection', sync.online ? 'Online' : 'Offline'),
          KV('Last sync', _ago(sync.lastSync)),
          KV('Waiting to send', '${sync.waiting}'),
          if (next != null && sync.online) KV('Next sync', _when(next)),
          if (sync.failed > 0) KV('Not saved (needs attention)', '${sync.failed}'),
          if (sync.lastError != null) ...[
            const SizedBox(height: 8),
            InfoBar(title: const Text('Sync'), content: Text(sync.lastError!), severity: InfoBarSeverity.warning, isLong: true),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
              onPressed: sync.syncing
                  ? null
                  : () async {
                      if (!sync.online) await sync.probe();
                      await sync.syncNow();
                    },
              child: sync.syncing
                  ? const SizedBox(width: 16, height: 16, child: ProgressRing(strokeWidth: 2))
                  : const Text('Sync now'),
            ),
            if (sync.failed > 0) Button(onPressed: sync.syncing ? null : sync.retryAllFailed, child: const Text('Try the failed ones again')),
          ]),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Changes on this computer', style: tStrong),
            const SizedBox(height: 8),
            for (final i in items) _ItemRow(i),
          ],
        ]);
      },
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.item);
  final OutboxItem item;

  @override
  Widget build(BuildContext context) {
    final sync = Sync.instance;
    final bad = item.status == 'failed';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: bad ? pal.errorSoft : pal.subtle,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(bad ? FluentIcons.error_badge : FluentIcons.clock, size: 14, color: bad ? pal.error : pal.inkMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.label, style: tStrong),
            Text('${fDate(toSalon(item.createdAt))} ${hm(toSalon(item.createdAt))}', style: tCaption),
            if (bad && item.error != null) Text(item.error!, style: TextStyle(color: pal.error, fontSize: 12)),
          ]),
        ),
        if (bad) ...[
          Button(onPressed: sync.syncing ? null : () => sync.retry(item), child: const Text('Try again')),
          const SizedBox(width: 6),
          Button(
            onPressed: sync.syncing
                ? null
                : () async {
                    if (await confirm(context, 'Discard this change?', '"${item.label}" was not saved on the server. Discard it from this computer?',
                        action: 'Discard', danger: true)) {
                      await sync.discard(item);
                    }
                  },
            child: const Text('Discard'),
          ),
        ],
      ]),
    );
  }
}
