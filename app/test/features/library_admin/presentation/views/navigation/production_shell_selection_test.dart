import 'package:hentai_library/features/library_admin/presentation/views/navigation/app_navigation.dart';
import 'package:hentai_library/features/library_admin/presentation/views/navigation/production_shell_adapters.dart';
import 'package:hentai_library/shared/application/navigation/app_routes.dart';
import 'package:test/test.dart';

void main() {
  test('activeNavIdForPath leaves /media with empty selection', () {
    expect(AppNavigation.activeNavIdForPath(AppRoutes.media), isEmpty);
    expect(AppNavigation.activeNavIdForPath(AppRoutes.collections), isEmpty);
  });

  test('productionSelectedNavId does not select Home on /media', () {
    expect(productionSelectedNavId(path: AppRoutes.media), isEmpty);
    expect(
      productionSelectedNavId(path: AppRoutes.media),
      isNot(AppNavigation.navIdHome),
    );
  });

  test('history selects Rail history; trash stays empty', () {
    expect(
      productionSelectedNavId(path: AppRoutes.history),
      AppNavigation.navIdHistory,
    );
    expect(productionSelectedNavId(path: AppRoutes.trash), isEmpty);
  });
}
