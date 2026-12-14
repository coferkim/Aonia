import 'dart:io';

import 'package:aonia/main.dart';
import 'package:aonia/ui/release_settings.dart';
import 'package:aonia/updates/releases.dart';
import 'package:aonia/updates/update_package.dart' show UpdateTransfer;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'support/studio_fixture.dart';

class _StartupUpdates extends ReleaseUpdates {
  bool first = true;
  int checks = 0;

  @override
  Future<bool> recordLaunch() async {
    final show = first;
    first = false;
    return show;
  }

  @override
  Future<UpdateStatus> check({bool manual = false}) async {
    checks++;
    latest = const StableVersion(9, 0, 0);
    return status = checks == 1
        ? UpdateStatus.available
        : UpdateStatus.unavailable;
  }
}

void main() {
  test('the packaged release includes offline notes', () {
    expect(releaseNotes[appVersion], isNotEmpty);
  });

  group('installed version history', () {
    late Directory root;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('aonia-notes-');
      addTearDown(() => root.delete(recursive: true));
    });

    ReleaseUpdates device(String version) {
      final model = ReleaseUpdates(
        version: version,
        preferences: DeviceUpdatePreferences(directory: () async => root),
        transfer: UpdateTransfer(directory: () async => root),
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      addTearDown(model.dispose);
      return model;
    }

    test('clean install stays quiet, each upgrade prompts once', () async {
      final first = device('1.7.2');
      expect(await first.recordLaunch(), isFalse);
      expect(await first.check(), UpdateStatus.unavailable);
      expect(await device('1.7.2').recordLaunch(), isFalse);
      expect(await device('1.7.3').recordLaunch(), isTrue);
      expect(await device('1.7.3').recordLaunch(), isFalse);
      expect(await device('1.7.2').recordLaunch(), isFalse);
      expect(await device('1.7.3').recordLaunch(), isFalse);
      expect(await device('1.10.0').recordLaunch(), isTrue);
    });

    test(
      'legacy install works offline and retains install confirmation',
      () async {
        final cache = await Directory.fromUri(
          root.uri.resolve('aonia-updates/'),
        ).create();
        final target = File.fromUri(cache.uri.resolve('install-target.txt'));
        await target.writeAsString(appVersion);
        final model = device(appVersion);
        await model.mute(true);
        expect(await model.recordLaunch(), isTrue);
        expect(await model.check(), UpdateStatus.unavailable);
        expect(model.transfer.confirmedVersion, appVersion);
        expect(await target.exists(), isFalse);
        expect(await device(appVersion).recordLaunch(), isFalse);
      },
    );

    test(
      'recognizes a legacy manual upgrade without the download folder',
      () async {
        await File.fromUri(root.uri.resolve('appearance.json'))
            .writeAsString('{}');
        expect(await device(appVersion).recordLaunch(), isTrue);
        expect(await device(appVersion).recordLaunch(), isFalse);
      },
    );
  });

  final notes = find.byKey(const ValueKey('release-notes'));
  final dismiss = find.byKey(const ValueKey('release-notes-dismiss'));
  testWidgets(
    'upgrade shows installed notes once without stacking a newer offer',
    (tester) async {
      final model = _StartupUpdates();
      addTearDown(model.dispose);
      Future<void> launch() async {
        await tester.pumpWidget(
          AoniaApp(connect: () async => TestStudio(), updates: model),
        );
        await tester.pumpAndSettle();
      }

      await launch();
      expect(model.checks, 1);
      expect(notes, findsOneWidget);
      expect(find.text('Aonia $appVersion'), findsOneWidget);
      expect(find.byKey(const ValueKey('release-snooze')), findsNothing);
      await tester.ensureVisible(dismiss);
      await tester.pumpAndSettle();
      await tester.tap(dismiss);
      await tester.pumpAndSettle();
      expect(notes, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await launch();
      expect(model.checks, 2);
      expect(notes, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('offline settings can reopen and scroll notes with large type', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final model = _StartupUpdates()..status = UpdateStatus.unavailable;
    addTearDown(model.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: SingleChildScrollView(child: ReleaseSettings(model: model)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('view-release-notes')));
    await tester.pumpAndSettle();
    expect(notes, findsOneWidget);
    expect(dismiss.hitTestable(), findsNothing);
    await tester.ensureVisible(dismiss);
    await tester.pumpAndSettle();
    await tester.tap(dismiss.hitTestable());
    await tester.pumpAndSettle();
    expect(notes, findsNothing);
    expect(model.checks, 0);
  });
}
