import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/home_library_dashboard_rows.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:flutter/widgets.dart';
import 'package:hentai_library/features/home/presentation/providers/home_scan_library_command_provider.dart';
import 'package:hentai_library/features/library_admin/public/providers/library_admin_state_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

HomeScanLibraryCommand createHomeScanLibraryCommand(Ref ref) {
  return (BuildContext context, String libraryId) => ref
      .read(libraryManagementCommandsProvider)
      .scanLibrary(context, libraryId);
}

HomeAlertSyncStatusFor createHomeAlertSyncStatus(Ref ref) {
  return ref.watch(librarySyncStateProvider).activity.homeStatusFor;
}
