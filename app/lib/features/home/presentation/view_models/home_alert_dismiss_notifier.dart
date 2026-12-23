import 'package:hentai_library/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hentai_library/features/home/domain/home_alert_dismissal.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/presentation/providers/home_alert_dismiss_repository_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_alert_dismiss_notifier.g.dart';

@Riverpod(keepAlive: true)
class HomeAlertDismissStore extends _$HomeAlertDismissStore {
  @override
  Future<Map<String, HomeAlertDismissEntry>> build() =>
      ref.read(homeAlertDismissRepositoryProvider).load();

  Future<void> dismiss(HomeLibraryAlert alert) async {
    await ref
        .read(homeAlertDismissRepositoryProvider)
        .dismiss(alert, DateTime.now());
    if (ref.mounted) ref.invalidateSelf();
  }

  Future<void> clearDismissAfterAlertSync(String libraryId) async {
    await ref
        .read(homeAlertDismissRepositoryProvider)
        .clearForLibrary(libraryId);
    if (ref.mounted) ref.invalidateSelf();
  }

  Future<void> clearForLibraryKind(
    String libraryId,
    HomeLibraryAlertKind kind,
  ) async {
    await ref
        .read(homeAlertDismissRepositoryProvider)
        .clearForLibraryKind(libraryId, kind);
    if (ref.mounted) ref.invalidateSelf();
  }
}

typedef AlertIdentity = (String, String);

extension HomeAlertIdentity on HomeLibraryAlert {
  AlertIdentity get identity => (dismissKey(), dismissFingerprint());
}

enum HideStatus { saving, failed }

final homeAlertHidesProvider =
    NotifierProvider<HomeAlertHides, Map<AlertIdentity, HideStatus>>(
      HomeAlertHides.new,
    );

/// Keep the optimistic overlay separate from both streams. A preference refresh
/// must not resubscribe to the catalog or expose an in-flight dismissal.
class HomeAlertHides extends Notifier<Map<AlertIdentity, HideStatus>> {
  @override
  Map<AlertIdentity, HideStatus> build() {
    ref.listen(homeLibraryAlertsStreamProvider, (_, next) {
      final current = next.asData?.value;
      if (current == null || state.isEmpty) return;
      final keys = current.map((alert) => alert.identity).toSet();
      state = {...state}
        ..removeWhere(
          (id, status) => status == HideStatus.failed && !keys.contains(id),
        );
    });
    return {};
  }

  Future<void> hide(HomeLibraryAlert alert) async {
    final id = alert.identity;
    if (state[id] == HideStatus.saving) return;
    state = {...state, id: HideStatus.saving};
    try {
      await ref.read(homeAlertDismissStoreProvider.notifier).dismiss(alert);
    } catch (_) {
      if (!ref.mounted) return;
      final current = ref.read(homeLibraryAlertsStreamProvider).value;
      state = {...state}..remove(id);
      if (current != null && current.any((item) => item.identity == id)) {
        state = {...state, id: HideStatus.failed};
      }
      return;
    }
    if (!ref.mounted) return;
    try {
      await ref.read(homeAlertDismissStoreProvider.future);
    } catch (_) {
      // The write committed. Only the read error is actionable by the stack.
    }
    if (ref.mounted) state = {...state}..remove(id);
  }
}
