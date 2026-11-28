import 'dart:async';

import 'package:flutter_hbb/models/remote_mouse_capture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('capture follows a forwarded click, not an unsolicited status',
      (tester) async {
    var acquisitions = 0;
    var releases = 0;
    final capture = RemoteMouseCapture(
      acquire: (_) async {
        acquisitions++;
        return true;
      },
      release: () => releases++,
    );
    capture.watch(5);
    capture.observe(5, 2);
    capture.mouseDown();
    capture.mouseUp();
    await tester.pump();
    expect(acquisitions, 0);

    capture.observe(5, 1);
    capture.mouseDown();
    capture.observe(5, 0);
    capture.observe(4, 2);
    capture.observe(5, 2);
    expect(acquisitions, 0);
    capture.mouseUp();
    await tester.pump();
    expect(capture.locked, isTrue);
    expect(acquisitions, 1);

    capture.observe(5, 1);
    expect(capture.locked, isFalse);
    expect(releases, 1);
    capture.watch(0);
  });

  testWidgets('timeout and local exit release without auto-relocking',
      (tester) async {
    var releases = 0;
    var acquisitions = 0;
    final capture = RemoteMouseCapture(
      acquire: (_) async {
        acquisitions++;
        return true;
      },
      release: () => releases++,
    );
    capture.watch(7);
    void clickToCapture() {
      capture.observe(7, 1);
      capture.mouseDown();
      capture.mouseUp();
      capture.observe(7, 2);
    }

    clickToCapture();
    await tester.pump();
    expect(capture.locked, isTrue);
    await tester.pump(const Duration(milliseconds: 751));
    expect(capture.locked, isFalse);
    expect(releases, 1);
    capture.observe(7, 2);
    await tester.pump();
    expect(acquisitions, 1);

    clickToCapture();
    await tester.pump();
    expect(capture.locked, isTrue);
    capture.suspend();
    capture.observe(7, 2);
    capture.mouseDown();
    capture.mouseUp();
    await tester.pump();
    expect(capture.locked, isFalse);
    expect(acquisitions, 2);
    expect(releases, 2);
    capture.watch(0);
  });

  testWidgets('stale asynchronous Win32 lock cannot survive a display change',
      (tester) async {
    final ready = Completer<void>();
    var clipped = false;
    final capture = RemoteMouseCapture(
      acquire: (isCurrent) async {
        await ready.future;
        if (isCurrent()) clipped = true;
        return clipped;
      },
      release: () => clipped = false,
    );
    capture.watch(7);
    capture.observe(7, 1);
    capture.mouseDown();
    capture.mouseUp();
    capture.observe(7, 2);
    capture.watch(8);
    ready.complete();
    capture.observe(7, 2);
    await tester.pump();
    expect(clipped, isFalse);
    expect(capture.locked, isFalse);
    capture.watch(0);
  });
}
