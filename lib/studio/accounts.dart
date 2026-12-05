import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../api/netease.dart';
import '../features/service.dart';
import '../features/social.dart';
import 'backend.dart';
import 'controller.dart';
import 'storage.dart';

class SavedAccount {
  const SavedAccount({
    required this.id,
    required this.name,
    this.avatar,
    this.signature = '',
    this.vipLabel,
    this.tier,
    this.session = const {},
    this.lastUsedAt = 0,
  });

  final String id;
  final String name;
  final String? avatar;
  final String signature;
  final String? vipLabel;
  final MemberTier? tier;
  final Json session;
  final int lastUsedAt;

  bool get isStandard => tier == MemberTier.standard;

  bool hasValidSession([DateTime? now]) {
    if (session.isEmpty) return false;
    final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    var hasActiveEntry = false;
    for (final entry in session.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final cookie = value['value'];
      if (cookie is! String || cookie.isEmpty) continue;
      final until = value['until'];
      if (until is num && until.toInt() <= currentMs) continue;
      hasActiveEntry = true;
      if (entry.key == 'MUSIC_U' || entry.key == 'MUSIC_A_T') return true;
    }
    return hasActiveEntry;
  }

  SavedAccount copyWith({
    String? name,
    String? avatar,
    bool clearAvatar = false,
    String? signature,
    String? vipLabel,
    bool clearVipLabel = false,
    MemberTier? tier,
    Json? session,
    int? lastUsedAt,
  }) => SavedAccount(
    id: id,
    name: name ?? this.name,
    avatar: clearAvatar ? null : (avatar ?? this.avatar),
    signature: signature ?? this.signature,
    vipLabel: clearVipLabel ? null : (vipLabel ?? this.vipLabel),
    tier: tier ?? this.tier,
    session: session ?? this.session,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );

  Json toJson() => {
    'id': id,
    'name': name,
    if (avatar != null) 'avatar': avatar,
    if (signature.isNotEmpty) 'signature': signature,
    if (vipLabel != null) 'vipLabel': vipLabel,
    if (tier != null) 'tier': tier!.name,
    'session': session,
    'lastUsedAt': lastUsedAt,
  };

  static SavedAccount? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = raw['id'] is String ? (raw['id'] as String).trim() : '';
    final name = raw['name'] is String ? (raw['name'] as String).trim() : '';
    if (id.isEmpty || name.isEmpty) return null;
    final sessionRaw = raw['session'];
    final session = <String, dynamic>{};
    if (sessionRaw is Map) {
      for (final entry in sessionRaw.entries) {
        if (entry.value is Map) {
          final inner = entry.value as Map;
          session['${entry.key}'] = <String, dynamic>{
            for (final field in inner.entries) '${field.key}': field.value,
          };
        }
      }
    }
    MemberTier? tier;
    if (raw['tier'] is String) {
      for (final candidate in MemberTier.values) {
        if (candidate.name == raw['tier']) {
          tier = candidate;
          break;
        }
      }
    }
    final lastUsed = raw['lastUsedAt'];
    return SavedAccount(
      id: id,
      name: name,
      avatar: raw['avatar'] is String && (raw['avatar'] as String).isNotEmpty
          ? raw['avatar'] as String
          : null,
      signature: raw['signature'] is String ? raw['signature'] as String : '',
      vipLabel:
          raw['vipLabel'] is String && (raw['vipLabel'] as String).isNotEmpty
          ? raw['vipLabel'] as String
          : null,
      tier: tier,
      session: session,
      lastUsedAt: lastUsed is num ? lastUsed.toInt() : 0,
    );
  }
}

class AddAccountToken {
  const AddAccountToken({
    required this.previousSnapshot,
    required this.previousActiveId,
  });

  final Json? previousSnapshot;
  final String? previousActiveId;
}

class AccountManager extends ChangeNotifier {
  AccountManager(
    this._studio, {
    Directory? directory,
    DateTime Function()? clock,
  }) : _store = directory == null
           ? null
           : AtomicStore(
               File.fromUri(directory.uri.resolve('accounts.sealed')),
             ),
       _clock = clock ?? DateTime.now;

  final StudioController _studio;
  final AtomicStore? _store;
  final DateTime Function() _clock;

  final List<SavedAccount> _accounts = [];
  String? _activeId;
  bool _loaded = false;
  bool _busy = false;
  bool _closed = false;
  String? _switchingId;
  Future<void>? _loading;
  Future<void> _writes = Future.value();

  bool get loaded => _loaded;
  bool get busy => _busy;
  String? get switchingId => _switchingId;
  String? get activeId => _activeId;
  bool get canSwitch => _studio.backend is AccountSwitching;
  Future<void> get settled => _writes;

  SavedAccount? get active {
    final id = _activeId;
    if (id == null) return null;
    for (final account in _accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  List<SavedAccount> get saved {
    final copy = [..._accounts];
    copy.sort((a, b) {
      if (a.id == _activeId && b.id != _activeId) return -1;
      if (b.id == _activeId && a.id != _activeId) return 1;
      return b.lastUsedAt.compareTo(a.lastUsedAt);
    });
    return List.unmodifiable(copy);
  }

  AccountSwitching? get _switcher => _studio.backend is AccountSwitching
      ? _studio.backend as AccountSwitching
      : null;

  void _emit() {
    if (!_closed) notifyListeners();
  }

  Json _cloneSession(Json raw) {
    final copy = <String, dynamic>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is Map) {
        copy[entry.key] = <String, dynamic>{
          for (final field in value.entries) '${field.key}': field.value,
        };
      }
    }
    return copy;
  }

  Future<Uint8List?> _protect(String method, Uint8List bytes) async {
    try {
      return await SessionVault.channel.invokeMethod<Uint8List>(method, bytes);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> load() => _loading ??= _loadImpl();

  Future<void> _loadImpl() async {
    final store = _store;
    if (store != null && await store.file.exists()) {
      try {
        final sealed = await store.file.readAsBytes();
        final clear = await _protect('open', sealed);
        if (clear != null) {
          final decoded = jsonDecode(utf8.decode(clear));
          if (decoded is Map) {
            final entries = decoded['accounts'];
            if (entries is List) {
              for (final item in entries) {
                final parsed = SavedAccount.fromJson(item);
                if (parsed != null &&
                    !_accounts.any((existing) => existing.id == parsed.id)) {
                  _accounts.add(parsed);
                }
              }
            }
            final savedActive = decoded['activeId'];
            if (_activeId == null &&
                savedActive is String &&
                _accounts.any((account) => account.id == savedActive)) {
              _activeId = savedActive;
            }
          }
        }
      } on FormatException {
        // Ignore corrupted vault file; fresh logins will rewrite it cleanly.
      } on FileSystemException {
        // Ignore temporary I/O errors when opening saved accounts.
      }
    }
    _loaded = true;
    _emit();
  }

  Future<void> _persist() {
    final store = _store;
    if (store == null || _closed) return _writes;
    final payload = jsonEncode({
      'version': 1,
      'activeId': _activeId,
      'accounts': [for (final account in _accounts) account.toJson()],
    });
    final empty = _accounts.isEmpty;
    final task = _writes.catchError((Object _) {}).then((_) async {
      if (_closed) return;
      if (empty) {
        await store.write(null);
        return;
      }
      final sealed = await _protect(
        'seal',
        Uint8List.fromList(utf8.encode(payload)),
      );
      if (sealed != null && !_closed) {
        await store.write(sealed);
      }
    });
    _writes = task.catchError((Object _) {});
    return task;
  }

  SavedAccount _upsertAccount(
    SocialUser user, {
    Membership? membership,
    Json? session,
  }) {
    final nowMs = _clock().millisecondsSinceEpoch;
    final member = membership ?? user.membership;
    final index = _accounts.indexWhere((account) => account.id == user.id);
    final existing = index >= 0 ? _accounts[index] : null;
    final nextSession = session != null && session.isNotEmpty
        ? _cloneSession(session)
        : (existing?.session ?? const <String, dynamic>{});
    final updated = SavedAccount(
      id: user.id,
      name: user.name,
      avatar: user.avatar ?? existing?.avatar,
      signature: user.signature.isNotEmpty
          ? user.signature
          : (existing?.signature ?? ''),
      vipLabel: member?.label ?? existing?.vipLabel,
      tier: member?.tier ?? existing?.tier,
      session: nextSession,
      lastUsedAt: nowMs,
    );
    if (index >= 0) {
      _accounts[index] = updated;
    } else {
      _accounts.add(updated);
    }
    return updated;
  }

  Future<SavedAccount?> syncCurrent({
    SocialUser? knownUser,
    Membership? knownMembership,
    bool fetchMembership = false,
    bool bypassViewerCache = false,
  }) async {
    await load();
    if (_closed) return null;
    SocialUser? user = knownUser;
    if (user == null) {
      try {
        user = bypassViewerCache
            ? await SocialApi(_studio.backend.runFeature).me()
            : await _studio.viewer;
      } catch (_) {
        return active;
      }
    }
    if (_closed) return null;
    if (user == null) {
      if (_activeId != null) {
        _activeId = null;
        await _persist();
        _emit();
      }
      return null;
    }
    Membership? membership = knownMembership;
    if (fetchMembership && membership == null) {
      try {
        membership = await SocialApi(
          _studio.backend.runFeature,
        ).membership(user.id);
      } catch (_) {}
    }
    if (_closed) return null;
    final captured = _switcher?.captureSession();
    final updated = _upsertAccount(
      user,
      membership: membership,
      session: captured,
    );
    _activeId = updated.id;
    await _persist();
    _emit();
    return updated;
  }

  Future<SavedAccount> switchTo(String accountId) async {
    await load();
    if (_busy) throw const FeatureFailure('正在处理账号操作，请稍候');
    final targetIndex = _accounts.indexWhere(
      (account) => account.id == accountId,
    );
    if (targetIndex < 0) throw const FeatureFailure('找不到该已保存账号');
    final target = _accounts[targetIndex];
    if (_activeId == accountId && target.hasValidSession(_clock())) {
      return target;
    }
    final switcher = _switcher;
    if (switcher == null) {
      throw const FeatureFailure('当前运行模式不支持切换账号');
    }
    if (target.session.isEmpty) {
      throw FeatureFailure('${target.name} 的登录状态已过期，请重新登录');
    }

    _busy = true;
    _switchingId = accountId;
    _emit();

    final previousActiveId = _activeId;
    final previousSnapshot = _cloneSession(switcher.captureSession());
    if (previousActiveId != null && previousSnapshot.isNotEmpty) {
      final prevIndex = _accounts.indexWhere(
        (account) => account.id == previousActiveId,
      );
      if (prevIndex >= 0) {
        _accounts[prevIndex] = _accounts[prevIndex].copyWith(
          session: previousSnapshot,
        );
      }
    }

    try {
      await switcher.applySession(_cloneSession(target.session));
      final api = SocialApi(_studio.backend.runFeature);
      final verified = await api.me();
      if (verified == null) {
        // Restore previous active session so user is never left stranded.
        if (previousSnapshot.isNotEmpty) {
          await switcher.applySession(previousSnapshot);
        } else {
          await switcher.clearActiveSession();
        }
        final expiredIndex = _accounts.indexWhere((a) => a.id == accountId);
        if (expiredIndex >= 0) {
          _accounts[expiredIndex] = _accounts[expiredIndex].copyWith(
            session: const {},
          );
          await _persist();
        }
        throw FeatureFailure('${target.name} 的登录状态已过期，请重新登录');
      }

      Membership? membership;
      try {
        membership = await api.membership(verified.id);
      } catch (_) {}
      final freshSession = switcher.captureSession();
      final updated = _upsertAccount(
        verified,
        membership: membership,
        session: freshSession.isNotEmpty ? freshSession : target.session,
      );
      _activeId = updated.id;
      await _persist();
      await _studio.onAccountSwitched(syncAccounts: false);
      _studio.notifyUser('已切换至 ${updated.name}');
      return updated;
    } catch (error) {
      if (error is! FeatureFailure) {
        if (previousSnapshot.isNotEmpty) {
          await switcher.applySession(previousSnapshot);
        } else {
          await switcher.clearActiveSession();
        }
        throw const FeatureFailure('切换账号失败，请检查网络后重试');
      }
      rethrow;
    } finally {
      _busy = false;
      _switchingId = null;
      _emit();
    }
  }

  Future<AddAccountToken> beginAddAccount() async {
    await load();
    await syncCurrent();
    final switcher = _switcher;
    final previousSnapshot = switcher == null
        ? null
        : _cloneSession(switcher.captureSession());
    final previousActiveId = _activeId;
    if (switcher != null) {
      await switcher.clearActiveSession();
    }
    return AddAccountToken(
      previousSnapshot: previousSnapshot,
      previousActiveId: previousActiveId,
    );
  }

  Future<void> cancelAddAccount(AddAccountToken token) async {
    final switcher = _switcher;
    if (switcher != null) {
      final previous = token.previousSnapshot;
      if (previous != null && previous.isNotEmpty) {
        await switcher.applySession(_cloneSession(previous));
      } else {
        await switcher.clearActiveSession();
      }
    }
    _activeId = token.previousActiveId;
    _emit();
  }

  Future<SavedAccount?> completeAddAccount() async {
    final added = await syncCurrent(
      fetchMembership: true,
      bypassViewerCache: true,
    );
    await _studio.onAccountSwitched(syncAccounts: false);
    if (added != null) {
      _studio.notifyUser('已登录 ${added.name}');
    }
    return added;
  }

  Future<void> logoutCurrent() async {
    await load();
    if (_busy) return;
    _busy = true;
    _emit();
    try {
      String? currentId = _activeId;
      if (currentId == null) {
        try {
          currentId = (await _studio.viewer)?.id;
        } catch (_) {}
      }
      FeatureReply(
        await _studio.backend.runFeature(NeteaseEndpoint.logout, {
          'timestamp': _clock().millisecondsSinceEpoch,
        }),
      ).requireSuccess();
      if (currentId != null) {
        _accounts.removeWhere((account) => account.id == currentId);
      }
      _activeId = null;
      await _switcher?.clearActiveSession();
      await _persist();
      await _studio.onAccountSwitched(syncAccounts: false);
      _studio.notifyUser('已退出当前账号');
    } finally {
      _busy = false;
      _emit();
    }
  }

  Future<void> removeSaved(String accountId) async {
    await load();
    if (_busy) return;
    if (accountId == _activeId) {
      await logoutCurrent();
      return;
    }
    _accounts.removeWhere((account) => account.id == accountId);
    await _persist();
    _emit();
    _studio.notifyUser('已移除保存的账号');
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
