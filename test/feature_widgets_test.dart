import 'dart:typed_data';

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/feature_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed;

typedef Endpoint = NeteaseEndpoint;

void main() {
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder.hitTestable());
    await tester.pumpAndSettle();
  }

  Json result(Json body) => {'status': 200, 'body': body};
  Future<void> openServices(WidgetTester tester) async {
    expect(keyed('features'), findsNothing);
    await tap(tester, keyed('app-settings'));
    await tester.scrollUntilVisible(
      keyed('features'),
      240,
      scrollable: find
          .descendant(
            of: keyed('settings-scroll'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tap(tester, keyed('features'));
  }

  testWidgets(
    'the directory and per-keystroke route search stay offline and focused; mutations require confirmation',
    (tester) async {
      final calls = <Json>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add({'module': endpoint.module, ...args});
          return result({
            'code': 200,
            'playlist': {'id': 9, 'name': args['name']},
          });
        };
      await launch(tester, backend);
      await openServices(tester);
      await tap(tester, keyed('feature-search-open'));
      await tester.enterText(keyed('feature-search'), '/playlist');
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '/playlist/create',
          selection: TextSelection.collapsed(offset: 16),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, true);
      await tap(tester, keyed('feature-playlist_create'));
      await tap(tester, keyed('feature-run'));
      expect(find.text('请填写名称'), findsOneWidget);
      await tester.enterText(keyed('field-name'), '沿岸');
      await tap(tester, keyed('feature-run'));
      await tap(tester, find.text('取消'));
      expect(calls, isEmpty);
      await tap(tester, keyed('feature-run'));
      await tap(tester, keyed('feature-confirm'));
      expect(calls, [
        {'module': 'playlist_create', 'name': '沿岸'},
      ]);
      expect(find.text('已完成'), findsOneWidget);
      await tap(tester, keyed('feature-row-0'));
      expect(tester.widget<GlassInput>(keyed('field-id')).initialValue, '9');
      expect(calls, hasLength(1));
    },
  );

  testWidgets(
    'my playlists obtains the signed-in account, follows a playlist and plays a returned song',
    (tester) async {
      final calls = <Endpoint>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          if (endpoint == Endpoint.userAccount) {
            return result({
              'code': 200,
              'profile': {'userId': 73},
            });
          }
          if (endpoint == Endpoint.userPlaylist) {
            expect(args['uid'], '73');
            return result({
              'code': 200,
              'playlist': [
                {'id': 4, 'name': '回声'},
              ],
            });
          }
          expect(args['id'], '4');
          return result({
            'code': 200,
            'songs': [
              {'name': '夜雨', 'id': 19},
            ],
          });
        };
      await launch(tester, backend);
      await openServices(tester);
      await tap(tester, keyed('quick-user_playlist'));
      await tap(tester, keyed('feature-run'));
      await tap(tester, keyed('feature-row-0'));
      await tap(tester, keyed('feature-run'));
      await tap(tester, keyed('track-cloud:19'));
      expect(backend.played, ['cloud:19']);
      expect(calls, [
        Endpoint.userAccount,
        Endpoint.userPlaylist,
        Endpoint.playlistTrackAll,
      ]);
    },
  );

  testWidgets(
    'QR opens ready to scan; expired codes regenerate and authorization returns to the caller',
    (tester) async {
      final local = NeteaseMusic();
      addTearDown(local.close);
      var checks = 0;
      final calls = <Endpoint>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          if (endpoint == Endpoint.loginQrKey) {
            return result({
              'code': 200,
              'data': {'unikey': 'test'},
            });
          }
          if (endpoint == Endpoint.loginQrCreate) {
            return local.operations.loginQrCreate(args);
          }
          if (endpoint == Endpoint.logout) return result({'code': 200});
          checks++;
          return result({'code': checks == 1 ? 800 : 803});
        };
      await launch(tester, backend);
      await openServices(tester);
      await tap(tester, keyed('quick-qr'));
      expect(keyed('account-qr'), findsOneWidget);
      await tap(tester, keyed('qr-check'));
      expect(find.text('二维码已过期'), findsOneWidget);
      await tap(tester, keyed('qr-start'));
      expect(keyed('account-qr'), findsOneWidget);
      await tap(tester, keyed('qr-check'));
      expect(keyed('quick-qr'), findsOneWidget);
      expect(keyed('qr-start'), findsNothing);
      expect(
        calls.where((endpoint) => endpoint == Endpoint.loginQrCheck),
        hasLength(2),
      );
    },
  );

  testWidgets(
    'cloud upload passes picked bytes only after confirmation and explicit retry after a service denial',
    (tester) async {
      final calls = <String>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          expect(endpoint, Endpoint.cloud);
          final file = args['songFile'] as MusicUpload;
          expect(file.bytes, [5, 4, 3]);
          calls.add(file.name);
          return result(
            calls.length == 1
                ? {'code': 403, 'message': '上传未获授权'}
                : {'code': 200},
          );
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      var picked = false;
      await tester.pumpWidget(
        CupertinoApp(
          home: FeatureForm(
            studio: studio,
            endpoint: Endpoint.cloud,
            pick: (_) async {
              if (!picked) {
                picked = true;
                return null;
              }
              return MusicUpload('音乐.wav', Uint8List.fromList([5, 4, 3]));
            },
          ),
        ),
      );
      await tap(tester, keyed('field-songFile'));
      expect(find.text('未选择'), findsOneWidget);
      await tap(tester, keyed('field-songFile'));
      await tap(tester, keyed('feature-run'));
      expect(calls, isEmpty);
      await tap(tester, keyed('feature-confirm'));
      expect(find.text('上传未获授权'), findsOneWidget);
      await tap(tester, keyed('feature-edit'));
      expect(find.text('音乐.wav'), findsOneWidget);
      await tap(tester, keyed('feature-run'));
      await tap(tester, keyed('feature-confirm'));
      expect(find.text('已完成'), findsOneWidget);
      expect(calls, ['音乐.wav', '音乐.wav']);
    },
  );
}
