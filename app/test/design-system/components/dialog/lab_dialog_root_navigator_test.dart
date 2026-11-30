import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../support/pump_localized_app.dart';

void main() {
  testWidgets('LabDialogPresenter defaults to root navigator', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: Navigator(
        onGenerateRoute: (RouteSettings settings) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (BuildContext context) {
              if (settings.name == '/inner') {
                return Scaffold(
                  body: TextButton(
                    onPressed: () {
                      unawaited(
                        LabDialogPresenter.showBasic<void>(
                          context,
                          dialog: const M3EDialog(
                            title: 'RootDialog',
                            content: Text('dialog-body'),
                          ),
                        ),
                      );
                    },
                    child: const Text('OPEN'),
                  ),
                );
              }
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    unawaited(
                      Navigator.of(context).pushNamed('/inner'),
                    );
                  },
                  child: const Text('GO'),
                ),
              );
            },
          );
        },
      ),
    );

    await tester.tap(find.text('GO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
    expect(find.text('dialog-body'), findsOneWidget);

    // Pop the nested /inner route; dialog on root must remain.
    Navigator.of(
      tester.element(find.text('OPEN')),
      rootNavigator: false,
    ).pop();
    await tester.pumpAndSettle();

    expect(find.text('dialog-body'), findsOneWidget);
    expect(find.text('GO'), findsOneWidget);
  });

  testWidgets('LabDialogPresenter can mount on the local navigator', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: Navigator(
        onGenerateRoute: (RouteSettings settings) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (BuildContext context) {
              if (settings.name == '/inner') {
                return Scaffold(
                  body: TextButton(
                    onPressed: () {
                      unawaited(
                        LabDialogPresenter.showBasic<void>(
                          context,
                          useRootNavigator: false,
                          dialog: const M3EDialog(
                            title: 'LocalDialog',
                            content: Text('local-body'),
                          ),
                        ),
                      );
                    },
                    child: const Text('OPEN'),
                  ),
                );
              }
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    unawaited(
                      Navigator.of(context).pushNamed('/inner'),
                    );
                  },
                  child: const Text('GO'),
                ),
              );
            },
          );
        },
      ),
    );

    await tester.tap(find.text('GO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
    expect(find.text('local-body'), findsOneWidget);

    // One pop closes the local dialog.
    Navigator.of(
      tester.element(find.text('OPEN')),
      rootNavigator: false,
    ).pop();
    await tester.pumpAndSettle();
    expect(find.text('local-body'), findsNothing);
    expect(find.text('OPEN'), findsOneWidget);
  });
}
