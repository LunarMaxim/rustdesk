import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/remote_display_tabs.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double width = 740}) => MaterialApp(
      home: Scaffold(
          body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child:
                    Column(mainAxisSize: MainAxisSize.min, children: [child]),
              ))),
    );

RemoteDisplayTabs _tabs(PeerInfo peer, int count,
        {String? all = 'All monitors', ValueChanged<int>? select}) =>
    RemoteDisplayTabs(
      displayCount: count,
      selected: peer.currentDisplayListenable,
      displayLabel: (i) => 'Monitor ${i + 1}',
      allDisplaysLabel: all,
      onSelected: select ?? (i) => peer.currentDisplay = i,
    );

Finder _selected() =>
    find.byWidgetPredicate((widget) => widget is ChoiceChip && widget.selected);

void main() {
  testWidgets('tabs appear only for multiple displays; select and fall back',
      (tester) async {
    final peer = PeerInfo();
    final clicks = <int>[];
    Future<void> update(int count, {String? all = 'All monitors'}) async {
      await tester.pumpWidget(_app(_tabs(peer, count, all: all, select: (i) {
        clicks.add(i);
        peer.currentDisplay = i;
      })));
      await tester.pumpAndSettle();
    }

    await update(0);
    expect(find.byType(ChoiceChip), findsNothing);
    await update(1);
    expect(find.byType(ChoiceChip), findsNothing);
    await update(3, all: null);
    expect(find.text('All monitors'), findsNothing);
    await tester.tap(find.text('Monitor 2'));
    await tester.pumpAndSettle();
    expect(clicks, [1]);
    expect(_label(tester), 'Monitor 2');

    await tester.tap(find.text('Monitor 2'));
    expect(clicks, [1]);
    await update(3);
    await tester.tap(find.text('All monitors'));
    await tester.pumpAndSettle();
    expect(clicks, [1, kAllDisplayValue]);
    expect(_label(tester), 'All monitors');

    // Display hot-unplug / refreshed peer state: the active selection and
    // display topology can change independently of the user's tap.
    peer.currentDisplay = 0;
    await update(1);
    expect(find.byType(ChoiceChip), findsNothing);
    await update(2);
    expect(find.text('Monitor 3'), findsNothing);
    expect(_label(tester), 'Monitor 1');
  });

  testWidgets('switching sessions preserves selection without cross-updates',
      (tester) async {
    final first = PeerInfo();
    final second = PeerInfo()..currentDisplay = 1;
    final outer = PageController();
    addTearDown(outer.dispose);
    await tester.pumpWidget(_app(SizedBox(
      height: 80,
      child: PageView(controller: outer, children: [
        _tabs(first, 2),
        _tabs(second, 2),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(_label(tester), 'Monitor 1');

    // Simulate selection changes from the existing shortcut or toolbar path.
    first.currentDisplay = kAllDisplayValue;
    await tester.pumpAndSettle();
    expect(_label(tester), 'All monitors');
    outer.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(_label(tester), 'Monitor 2');
    first.currentDisplay = 0;
    await tester.pumpAndSettle();
    expect(_label(tester), 'Monitor 2');
    outer.jumpToPage(0);
    await tester.pumpAndSettle();
    expect(_label(tester), 'Monitor 1');
    expect(second.currentDisplay, 1);
  });

  testWidgets('narrow strip reveals selection and supports mouse and keyboard',
      (tester) async {
    final peer = PeerInfo();
    await tester.pumpWidget(_app(_tabs(peer, 8), width: 190));
    await tester.pumpAndSettle();
    expect(find.text('Monitor 8').hitTestable(), findsNothing);

    final first = find.text('Monitor 1');
    // Activate the second chip without clicking the desktop viewport.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_label(tester), 'Monitor 2');

    peer.currentDisplay = 7;
    await tester.pumpAndSettle();
    expect(find.text('Monitor 8').hitTestable(), findsOneWidget);
    expect(first.hitTestable(), findsNothing);
    final scroll = find.byType(Scrollable);
    final position = tester.state<ScrollableState>(scroll).position;
    final before = position.pixels;
    final drag = await tester.startGesture(
      tester.getTopRight(scroll) + const Offset(-8, 20),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 6; i++) {
      await drag.moveBy(const Offset(-48, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(before));
    await tester.sendEventToBinding(PointerScrollEvent(
      position: tester.getCenter(scroll),
      scrollDelta: const Offset(1000, 0),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All monitors').hitTestable());
    await tester.pumpAndSettle();
    expect(_label(tester), 'All monitors');
    expect(tester.takeException(), isNull);
  });
}

String _label(WidgetTester tester) =>
    (tester.widget<ChoiceChip>(_selected()).label as Text).data!;
