import 'dart:convert';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/storage.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed;

class SwitchableTestStudio extends TestStudio implements AccountSwitching {
  Json activeSession = {};
  final Set<String> revokedTokens = {};

  String? get activeToken {
    final entry = activeSession['MUSIC_U'];
    return entry is Map ? entry['value'] as String? : null;
  }

  static Json sessionFor(String token) => {
    'MUSIC_U': {'value': token, 'until': null},
    '__csrf': {'value': 'csrf-$token', 'until': null},
  };

  @override
  Json captureSession() => {
    for (final entry in activeSession.entries)
      entry.key: Map<String, dynamic>.from(entry.value as Map),
  };

  @override
  Future<void> applySession(Json snapshot) async {
    activeSession = {
      for (final entry in snapshot.entries)
        entry.key: Map<String, dynamic>.from(entry.value as Map),
    };
  }

  @override
  Future<void> clearActiveSession() async {
    activeSession = {};
  }
}

void _wireSwitchableAccounts(SwitchableTestStudio backend) {
  final profiles = <String, Map<String, dynamic>>{
    'token-alpha': {
      'userId': 101,
      'nickname': '星河甲',
      'signature': '听见夜晚的潮汐',
      'vipType': 11,
    },
    'token-beta': {
      'userId': 202,
      'nickname': '云端乙',
      'signature': '普通听众账号',
      'vipType': 0,
    },
  };
  backend.featureCall = (endpoint, args) async {
    final token = backend.activeToken;
    final profile = token != null && !backend.revokedTokens.contains(token)
        ? profiles[token]
        : null;
    switch (endpoint) {
      case NeteaseEndpoint.loginStatus:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {'profile': profile},
          },
        };
      case NeteaseEndpoint.userDetail:
        final uid = '${args['uid']}';
        final match = profiles.values.firstWhere(
          (item) => '${item['userId']}' == uid,
          orElse: () => profile ?? <String, dynamic>{},
        );
        return {
          'status': 200,
          'body': {'code': 200, 'profile': match},
        };
      case NeteaseEndpoint.vipInfo:
      case NeteaseEndpoint.vipInfoV2:
        final isVip = profile?['vipType'] == 11;
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': isVip
                ? {
                    'redVipLevel': 7,
                    'isSvip': true,
                    'redplus': {
                      'vipCode': 220,
                      'expireTime': DateTime.now()
                          .add(const Duration(days: 60))
                          .millisecondsSinceEpoch,
                    },
                  }
                : {
                    'redVipLevel': 0,
                    'associator': {'vipCode': 0, 'expireTime': 0},
                  },
          },
        };
      case NeteaseEndpoint.captchaSent:
        return {
          'status': 200,
          'body': {'code': 200},
        };
      case NeteaseEndpoint.loginCellphone:
        final phone = '${args['phone']}';
        final nextToken = phone.endsWith('2222') ? 'token-beta' : 'token-alpha';
        backend.activeSession = SwitchableTestStudio.sessionFor(nextToken);
        return {
          'status': 200,
          'body': {'code': 200},
        };
      case NeteaseEndpoint.logout:
        backend.activeSession = {};
        return {
          'status': 200,
          'body': {'code': 200},
        };
      case NeteaseEndpoint.userPlaylist:
        return {
          'status': 200,
          'body': {'code': 200, 'playlist': const []},
        };
      case NeteaseEndpoint.listenDataTotal:
        return {
          'status': 200,
          'body': {'code': 200, 'data': const {}},
        };
      case NeteaseEndpoint.adListeningRights:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {'freeListenRemainTime': 900},
          },
        };
      default:
        return {
          'status': 200,
          'body': {'code': 200},
        };
    }
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'AccountManager seals multiple accounts, rolls back cancelled adds and expired switches safely',
    () async {
      final dir = await Directory.systemTemp.createTemp('aonia-accounts-test-');
      addTearDown(() => dir.delete(recursive: true));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SessionVault.channel,
        (call) async => Uint8List.fromList([
          for (final byte in call.arguments as Uint8List) 255 - byte,
        ]),
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SessionVault.channel, null),
      );

      final backend = SwitchableTestStudio()
        ..activeSession = SwitchableTestStudio.sessionFor('token-alpha');
      _wireSwitchableAccounts(backend);
      final studio = StudioController(backend, memory: PlaybackMemory(dir));
      addTearDown(studio.dispose);

      // Sync initial account A
      final first = await studio.accounts.syncCurrent(fetchMembership: true);
      expect(first?.id, '101');
      expect(first?.name, '星河甲');
      expect(first?.vipLabel, 'SVIP');
      await studio.accounts.settled;

      // Verify sealed file does not contain plaintext cookie token
      final vaultFile = File.fromUri(dir.uri.resolve('accounts.sealed'));
      expect(await vaultFile.exists(), isTrue);
      expect(
        latin1.decode(await vaultFile.readAsBytes()),
        isNot(contains('token-alpha')),
      );

      // Cancel adding an account restores Account A cleanly
      final cancelToken = await studio.accounts.beginAddAccount();
      expect(backend.activeToken, isNull);
      await studio.accounts.cancelAddAccount(cancelToken);
      expect(backend.activeToken, 'token-alpha');
      expect(studio.accounts.activeId, '101');

      // Add Account B without losing Account A
      final addToken = await studio.accounts.beginAddAccount();
      expect(addToken.previousActiveId, '101');
      await backend.runFeature(NeteaseEndpoint.loginCellphone, {
        'phone': '13800002222',
        'captcha': '1234',
      });
      final revBeforeAdd = studio.accountRevision;
      final added = await studio.accounts.completeAddAccount();
      expect(added?.id, '202');
      expect(added?.name, '云端乙');
      expect(added?.vipLabel, '普通用户');
      expect(studio.accountRevision, greaterThan(revBeforeAdd));
      expect(studio.accounts.saved.map((a) => a.id), ['202', '101']);
      await studio.accounts.settled;

      // Switch back to Account A
      final revBeforeSwitch = studio.accountRevision;
      await studio.accounts.switchTo('101');
      expect(backend.activeToken, 'token-alpha');
      expect(studio.accounts.activeId, '101');
      expect(studio.accountRevision, greaterThan(revBeforeSwitch));

      // Reopen fresh StudioController and verify encrypted multi-account persistence
      final backend2 = SwitchableTestStudio()
        ..activeSession = SwitchableTestStudio.sessionFor('token-alpha');
      _wireSwitchableAccounts(backend2);
      final studio2 = StudioController(backend2, memory: PlaybackMemory(dir));
      addTearDown(studio2.dispose);
      await studio2.accounts.load();
      expect(studio2.accounts.saved.map((a) => a.id), ['101', '202']);
      expect(studio2.accounts.activeId, '101');

      // Revoked session rollback keeps current Account A active and marks Account B expired
      backend2.revokedTokens.add('token-beta');
      await expectLater(
        () => studio2.accounts.switchTo('202'),
        throwsA(isA<FeatureFailure>()),
      );
      expect(backend2.activeToken, 'token-alpha');
      expect(studio2.accounts.activeId, '101');
      final beta = studio2.accounts.saved.firstWhere((a) => a.id == '202');
      expect(beta.hasValidSession(), isFalse);
    },
  );

  testWidgets(
    'redesigned AccountManagementPage lets users add, switch, remove and log out accounts cleanly',
    (tester) async {
      final backend = SwitchableTestStudio()
        ..activeSession = SwitchableTestStudio.sessionFor('token-alpha');
      _wireSwitchableAccounts(backend);
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      final appearance = Appearance();
      addTearDown(appearance.dispose);

      // Start on Settings -> tap 账号管理
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(home: AppearancePage(studio: studio)),
        ),
      );
      await tester.pumpAndSettle();

      final scroll = find
          .descendant(
            of: keyed('settings-scroll'),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        keyed('settings-account-manager'),
        240,
        scrollable: scroll,
      );
      await tester.ensureVisible(keyed('settings-account-manager'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('settings-account-manager'));
      await tester.pumpAndSettle();

      // Active hero shows Account A (SVIP) without ad-reward button
      expect(keyed('active-account-hero'), findsOneWidget);
      expect(find.text('星河甲'), findsAtLeastNWidgets(1));
      expect(find.text('当前使用'), findsOneWidget);
      expect(find.text('SVIP'), findsAtLeastNWidgets(1));
      expect(keyed('account-open-ad-reward'), findsNothing);
      expect(keyed('saved-account-101'), findsOneWidget);

      // Add Account B via SMS login inside AddAccountPage
      await tester.tap(keyed('add-account-button'));
      await tester.pumpAndSettle();
      expect(keyed('add-account-auth-card'), findsOneWidget);
      await tester.tap(find.text('短信登录'));
      await tester.pumpAndSettle();
      await tester.enterText(keyed('sms-phone'), '13800002222');
      await tester.enterText(keyed('sms-code'), '6543');
      await tester.tap(keyed('sms-submit'));
      await tester.pumpAndSettle();

      // Back on AccountManagementPage with Account B active (普通用户 -> shows ad-reward button!)
      expect(keyed('active-account-hero'), findsOneWidget);
      expect(find.text('云端乙'), findsAtLeastNWidgets(1));
      expect(keyed('account-open-ad-reward'), findsOneWidget);
      expect(keyed('saved-account-202'), findsOneWidget);
      expect(keyed('saved-account-101'), findsOneWidget);
      expect(keyed('switch-account-101'), findsOneWidget);

      // Switch back to Account A with 1 tap
      await tester.ensureVisible(keyed('switch-account-101'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('switch-account-101'));
      await tester.pumpAndSettle();
      expect(backend.activeToken, 'token-alpha');
      expect(studio.accounts.activeId, '101');
      expect(keyed('account-open-ad-reward'), findsNothing);
      expect(keyed('switch-account-202'), findsOneWidget);

      // Remove Account B from saved list
      await tester.ensureVisible(keyed('remove-account-202'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('remove-account-202'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('feature-confirm'));
      await tester.pumpAndSettle();
      expect(keyed('saved-account-202'), findsNothing);
      expect(studio.accounts.activeId, '101');

      // Log out current Account A -> transitions cleanly to inline guest login card
      await tester.ensureVisible(keyed('account-logout'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('account-logout'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('feature-confirm'));
      await tester.pumpAndSettle();
      expect(studio.accounts.activeId, isNull);
      expect(keyed('account-manager-guest-auth'), findsOneWidget);
    },
  );

  testWidgets(
    'ProfilePage exposes account management entry and AccountManagementPage stays overflow-free at 320px/1.8x',
    (tester) async {
      final backend = SwitchableTestStudio()
        ..activeSession = SwitchableTestStudio.sessionFor('token-alpha');
      _wireSwitchableAccounts(backend);
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      final appearance = Appearance();
      addTearDown(appearance.dispose);

      // Pre-populate second saved account
      await studio.accounts.syncCurrent(fetchMembership: true);
      final token = await studio.accounts.beginAddAccount();
      expect(token.previousActiveId, '101');
      backend.activeSession = SwitchableTestStudio.sessionFor('token-beta');
      await studio.accounts.completeAddAccount();

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.8),
            ),
            child: CupertinoApp(home: ProfilePage(studio: studio)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(keyed('profile-account-manager'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('profile-account-manager'));
      await tester.pumpAndSettle();
      expect(keyed('active-account-hero'), findsOneWidget);
      expect(keyed('saved-accounts-card'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
