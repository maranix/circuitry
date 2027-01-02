import 'dart:async';

import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_offline_sync/actions/sync_actions.dart';
import 'package:flutter_offline_sync/services/connectivity.dart';
import 'package:flutter_offline_sync/services/local_store.dart';
import 'package:flutter_offline_sync/services/sync_engine.dart';

/// Pure-widgets screen binding reactive streams and notifiers from [Circuit] services.
final class const SyncScreen({super.key}) extends StatefulWidget {
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  int _draftSequence = 1;

  @override
  Widget build(BuildContext context) {
    final circuit = CircuitProvider.of(context);
    final connectivity = circuit.get<ConnectivityMonitor>();
    final engine = circuit.get<SyncEngine>();

    return ColoredBox(
      color: const Color(0xFF111827),
      child: Directionality(
        textDirection: .ltr,
        child: Padding(
          padding:
              (MediaQuery.maybePaddingOf(context) ?? .zero) + const .all(20),
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  const Text(
                    'Field Notes Sync',
                    style: TextStyle(
                      color: Color(0xFFF9FAFB),
                      fontSize: 22,
                      fontWeight: .bold,
                      decoration: .none,
                    ),
                  ),
                  StreamBuilder<ConnectivityStatus>(
                    initialData: connectivity.current,
                    stream: connectivity.status,
                    builder: (_, snapshot) {
                      final isOnline = snapshot.data == .online;
                      return _StatusPill(
                        key: const Key('connectivity_pill'),
                        label: isOnline ? 'ONLINE' : 'OFFLINE',
                        color: isOnline
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<SyncBannerState>(
                valueListenable: engine.banner,
                builder: (_, state, _) => _SyncBanner(state: state),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  CircuitBuilder<SaveNoteOfflineAction>(
                    builder: (_, saveNote) => _ActionButton(
                      key: const Key('save_note_button'),
                      label: 'Save Note Offline',
                      color: const Color(0xFF2563EB),
                      onTap: () {
                        saveNote('Field note #$_draftSequence');
                        _draftSequence++;
                      },
                    ),
                  ),
                  CircuitBuilder<ToggleOnlineAction>(
                    builder: (_, toggleOnline) =>
                        StreamBuilder<ConnectivityStatus>(
                          initialData: connectivity.current,
                          stream: connectivity.status,
                          builder: (_, snapshot) {
                            final isOnline = snapshot.data == .online;
                            return _ActionButton(
                              key: const Key('toggle_online_button'),
                              label: isOnline ? 'Go Offline' : 'Go Online',
                              color: isOnline
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF059669),
                              onTap: toggleOnline.call,
                            );
                          },
                        ),
                  ),
                  CircuitBuilder<SyncNowAction>(
                    builder: (_, syncNow) => _ActionButton(
                      key: const Key('sync_now_button'),
                      label: 'Sync Now',
                      color: const Color(0xFF4F46E5),
                      onTap: () => unawaited(syncNow()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                'Local Queue',
                style: TextStyle(
                  color: Color(0xFF9CA3AF),
                  fontSize: 13,
                  fontWeight: .w600,
                  decoration: .none,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ValueListenableBuilder<List<NoteRecord>>(
                  valueListenable: engine.notes,
                  builder: (_, notes, _) {
                    if (notes.isEmpty) {
                      return const Center(
                        child: Text(
                          'No notes recorded yet.',
                          style: TextStyle(
                            color: Color(0xFF6B7280),
                            fontSize: 14,
                            decoration: .none,
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: notes.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final note = notes[index];
                        return _NoteRow(key: ValueKey(note.id), note: note);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class const _SyncBanner({required final SyncBannerState state})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (message, accent) = switch (state) {
      SyncIdle(:final pendingCount) => (
        pendingCount == 0
            ? 'All notes synced.'
            : '$pendingCount note(s) ready to sync.',
        const Color(0xFF38BDF8),
      ),
      SyncInProgress(:final pendingCount) => (
        'Syncing $pendingCount note(s)...',
        const Color(0xFFA78BFA),
      ),
      SyncSucceeded(:final syncedCount) => (
        'Synced $syncedCount note(s).',
        const Color(0xFF34D399),
      ),
      SyncOffline(:final pendingCount) => (
        pendingCount == 0
            ? 'Offline mode active. Notes will queue locally.'
            : 'Offline: $pendingCount pending note(s) queued.',
        const Color(0xFFFBBF24),
      ),
      SyncFailed(:final message) => (
        'Sync failed: $message',
        const Color(0xFFF87171),
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        border: Border.all(color: accent),
        borderRadius: const .all(.circular(8)),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 12, vertical: 10),
        child: Text(
          message,
          key: const Key('sync_banner_text'),
          style: TextStyle(color: accent, fontSize: 13, decoration: .none),
        ),
      ),
    );
  }
}

final class const _NoteRow({super.key, required final NoteRecord note})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isSynced = note.syncState == .synced;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFF1F2937),
        borderRadius: .all(.circular(8)),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                note.title,
                style: const TextStyle(
                  color: Color(0xFFF3F4F6),
                  fontSize: 15,
                  decoration: .none,
                ),
              ),
            ),
            const SizedBox(width: 12),
            _StatusPill(
              label: isSynced ? 'SYNCED' : 'PENDING',
              color: isSynced
                  ? const Color(0xFF10B981)
                  : const Color(0xFFF59E0B),
            ),
          ],
        ),
      ),
    );
  }
}

final class const _StatusPill({
  super.key,
  required final String label,
  required final Color color,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: color),
      borderRadius: const .all(.circular(999)),
    ),
    child: Padding(
      padding: const .symmetric(horizontal: 10, vertical: 4),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: .bold,
          decoration: .none,
        ),
      ),
    ),
  );
}

final class const _ActionButton({
  super.key,
  required final String label,
  required final Color color,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: .opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: const .all(.circular(8)),
          ),
          child: Padding(
            padding: const .symmetric(horizontal: 14, vertical: 10),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 13,
                  fontWeight: .w600,
                  decoration: .none,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
