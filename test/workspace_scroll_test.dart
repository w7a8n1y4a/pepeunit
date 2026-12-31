import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/account/account_profile_page.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/hive/scroll_behavior.dart';

import 'support/local_account.dart';

void main() {
  final bar = find.byKey(const ValueKey('workspace-content-scrollbar'));

  Future<void> checkScrollbar(WidgetTester tester, double width) async {
    final scrollbar = tester.widget<RawScrollbar>(bar);
    final controller = scrollbar.controller!;
    expect(tester.getRect(bar).right, width);
    expect(scrollbar.thumbVisibility, isTrue);
    expect(controller.position.maxScrollExtent, greaterThan(0));
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Scrollbar && widget.controller == controller,
      ),
      findsNothing,
    );
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: Offset(width - 20, 250),
        scrollDelta: const Offset(0, 65),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.offset, 65);
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.dragFrom(
      Offset(width - scrollbar.thickness! / 2, 15),
      const Offset(0, 85),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
  }

  testWidgets('page scrolls at the window edge with its content centered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1920, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const content = SizedBox(height: 2200);
    await tester.pumpWidget(
      const MaterialApp(
        scrollBehavior: UniformScrollBehavior(),
        home: Scaffold(
          body: WorkspacePage(title: 'Page', maxWidth: 900, child: content),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byWidget(content)).dx, 960);
    expect(tester.getSize(find.byWidget(content)).width, lessThan(900));
    await checkScrollbar(tester, 1920);
    await tester.binding.setSurfaceSize(const Size(375, 500));
    await tester.pumpAndSettle();
    await checkScrollbar(tester, 375);
  });

  for (final language in ['ru', 'en']) {
    testWidgets('profile uses a single edge scrollbar in $language', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1920, 500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final model = AppModel(store: MemoryVaultStore());
      addTearDown(model.dispose);
      useLocalAccount(model.vault);
      model.vault.language = language;
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(
            scrollBehavior: UniformScrollBehavior(),
            home: Scaffold(
              body: AccountProfilePage(
                settingsAnchor: ProfileSettingsAnchor.application,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final details = find.byType(DetailViewport);
      expect(tester.getRect(details).right, lessThan(1920));
      expect(
        tester.widget<DetailViewport>(details).controller,
        tester.widget<RawScrollbar>(bar).controller,
      );
      await checkScrollbar(tester, 1920);
      await tester.binding.setSurfaceSize(const Size(375, 500));
      await tester.pumpAndSettle();
      await checkScrollbar(tester, 375);
    });
  }
}
