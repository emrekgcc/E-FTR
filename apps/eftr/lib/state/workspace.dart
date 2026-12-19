import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../data/api.dart';
import '../data/demo_accounts.dart';
import '../data/phone_notifications.dart';
import '../data/session_storage.dart';
import '../domain/models.dart';

class Workspace extends ChangeNotifier {
  Workspace(
    this.api, {
    this.scenarios = const [],
    this.sessionStorage,
    this.liveMessages = false,
    this.ftrOnly = false,
    this.phoneNotifications,
  });
  final Api api;
  final List<DemoScenario> scenarios;
  final SessionStorage? sessionStorage;
  final bool liveMessages;
  final bool ftrOnly;
  final PhoneNotifications? phoneNotifications;
  bool get isDemo => scenarios.isNotEmpty;
  bool get canRememberSession => !isDemo && sessionStorage != null;
  bool get supportsPhoneNotifications => phoneNotifications != null;
  Account? account;
  List<Care> relationships = [];
  int get unreadMessages =>
      relationships.fold(0, (total, care) => total + care.unread);
  List<Json> clinics = [];
  Care? selected;
  String? error;
  String? syncError;
  bool busy = false;
  bool notificationAvailable = false;
  bool notificationActive = false;
  bool notificationBusy = false;
  String? notificationError;
  bool _phoneWasUsed = false;
  Future<void> _phoneTasks = Future<void>.value();
  StreamSubscription<String>? _tokenRefresh;
  DateTime? refreshedAt;
  Timer? _timer;
  Completer<void>? _messageWatch;
  Completer<void>? _messageRequest;
  int _identity = 0;
  int _selection = 0;
  int _refreshRevision = 0;
  Completer<void>? _refreshFinished;
  bool _disposed = false;
  Future<bool>? _emailActionsAvailable;

  Future<bool> emailActionsAvailable() =>
      _emailActionsAvailable ??= _loadEmailActions();

  Future<bool> _loadEmailActions() async {
    if (isDemo) return false;
    try {
      final result = await api.request('GET', '/v1/auth/email-actions');
      return result is Map && result['available'] == true;
    } on ApiFailure {
      return false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> restoreSession() async {
    if (!canRememberSession || busy || account != null) return;
    busy = true;
    _notify();
    final identity = ++_identity;
    try {
      final token = await sessionStorage!.read();
      if (identity != _identity || token == null || token.isEmpty) return;
      api.token = token;
      final result = await api.request('GET', '/v1/auth/me');
      if (identity != _identity) return;
      await _startSession(result, identity);
    } catch (failure) {
      if (identity != _identity) return;
      api.token = null;
      if (failure is ApiFailure && failure.status == 401) {
        await _forgetSavedSession();
      } else {
        error = 'Kayıtlı oturum açılmadı. Yeniden giriş yapabilirsiniz.';
      }
    } finally {
      if (identity == _identity) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> signIn(
    String email,
    String password, {
    String? name,
    String? invitation,
    bool rememberSession = false,
  }) async {
    if (busy) return;
    busy = true;
    error = null;
    _notify();
    final identity = ++_identity;
    try {
      if (canRememberSession && !await _forgetSavedSession()) {
        throw const ApiFailure('Cihazdaki oturum kaydı temizlenemedi.');
      }
      if (identity != _identity) return;
      final route = invitation != null
          ? 'activate'
          : name != null
          ? 'register'
          : 'login';
      final result = await api.request(
        'POST',
        '/v1/auth/$route',
        body: {
          'email': email.trim(),
          'password': password,
          if (name != null) 'name': name.trim(),
          if (invitation != null) 'invitation': invitation.trim(),
        },
      );
      if (identity != _identity) return;
      api.token = result['token'];
      var saved = true;
      if (canRememberSession && rememberSession) {
        try {
          await sessionStorage!.write(api.token!);
        } catch (_) {
          saved = false;
        }
      }
      if (identity != _identity) return;
      await _startSession(result['user'], identity);
      if (!saved && identity == _identity) {
        error = 'Giriş açıldı ancak oturum bu cihaza kaydedilemedi.';
      }
    } catch (e) {
      if (identity == _identity) error = e.toString();
    } finally {
      if (identity == _identity) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> _startSession(dynamic user, int identity) async {
    account = Account.fromJson(Map<String, dynamic>.from(user));
    await refresh();
    if (identity != _identity || account == null) return;
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => refresh(silent: true),
    );
    if (liveMessages) {
      _stopWatchingMessages();
      final stop = _messageWatch = Completer<void>();
      unawaited(_watchMessages(identity, stop));
    }
    unawaited(_loadPhoneNotifications(identity));
  }

  void onResume() {
    if (account == null) return;
    unawaited(refresh(silent: true));
    unawaited(_loadPhoneNotifications(_identity));
  }

  Future<void> refreshPhoneNotifications() =>
      _loadPhoneNotifications(_identity);

  Future<void> _queuePhone(Future<void> Function() operation) {
    final next = _phoneTasks.then((_) => operation());
    _phoneTasks = next.catchError((Object _) {});
    return next;
  }

  Future<void> _loadPhoneNotifications(int identity) {
    final phone = phoneNotifications;
    final accountId = account?.id;
    if (phone == null || accountId == null) return Future<void>.value();
    return _queuePhone(() async {
      if (identity != _identity) return;
      notificationBusy = true;
      notificationError = null;
      _notify();
      try {
        final status = await api.request('GET', '/v1/push-device');
        if (identity != _identity) return;
        notificationAvailable = status['available'] == true;
        notificationActive =
            status['registered'] == true && notificationAvailable;
        if (!notificationAvailable) {
          await _tokenRefresh?.cancel();
          _tokenRefresh = null;
          return;
        }
        final optedIn = await phone.optedIn(accountId);
        if (identity != _identity) return;
        if (optedIn) {
          await _registerPhone(
            phone,
            identity,
            accountId,
            askPermission: false,
          );
        } else if (notificationActive) {
          await api.request('DELETE', '/v1/push-device');
          if (identity == _identity) notificationActive = false;
        }
      } catch (_) {
        if (identity == _identity) {
          notificationError =
              'Telefon bildirimi ayarı doğrulanamadı. Tekrar deneyin.';
        }
      } finally {
        if (identity == _identity) {
          notificationBusy = false;
          _notify();
        }
      }
    });
  }

  Future<void> _registerPhone(
    PhoneNotifications phone,
    int identity,
    String accountId, {
    required bool askPermission,
  }) async {
    await _tokenRefresh?.cancel();
    _tokenRefresh = null;
    if (identity != _identity) return;
    _phoneWasUsed = true;
    final installationId = await phone.registrationId(
      requestPermission: askPermission,
    );
    if (identity != _identity) return;
    if (installationId == null || installationId.isEmpty) {
      if (notificationActive) {
        await api.request('DELETE', '/v1/push-device');
      }
      try {
        await phone.deactivate();
        if (identity == _identity) _phoneWasUsed = false;
      } catch (_) {
        // There may be no provider registration when permission is denied.
      }
      if (identity == _identity) {
        notificationActive = false;
        notificationError =
            'Telefon bildirim izni alınamadı. Cihaz ayarlarını kontrol edin.';
      }
      return;
    }
    if (askPermission) await phone.setOptIn(accountId, true);
    if (identity != _identity) return;
    await api.request(
      'PUT',
      '/v1/push-device',
      body: {'installation_id': installationId},
    );
    if (identity != _identity) return;
    notificationActive = true;
    notificationError = null;
    _tokenRefresh = phone.registrationChanges.listen(
      (value) {
        unawaited(
          _queuePhone(() async {
            if (identity != _identity || !notificationActive) return;
            try {
              await api.request(
                'PUT',
                '/v1/push-device',
                body: {'installation_id': value},
              );
            } catch (_) {
              if (identity == _identity) {
                notificationActive = false;
                notificationError =
                    'Telefon bildirimi kaydı yenilenemedi. Tekrar deneyin.';
                _notify();
              }
            }
          }),
        );
      },
      onError: (Object _) {
        if (identity == _identity) {
          notificationError =
              'Telefon bildirimi kaydı yenilenemedi. Tekrar deneyin.';
          _notify();
        }
      },
    );
  }

  Future<void> setPhoneNotifications(bool enabled) {
    final phone = phoneNotifications;
    final accountId = account?.id;
    final identity = _identity;
    if (phone == null ||
        accountId == null ||
        !notificationAvailable ||
        notificationBusy) {
      return Future<void>.value();
    }
    notificationBusy = true;
    notificationError = null;
    _notify();
    return _queuePhone(() async {
      if (identity != _identity) return;
      try {
        if (enabled) {
          await _registerPhone(phone, identity, accountId, askPermission: true);
        } else {
          await _tokenRefresh?.cancel();
          _tokenRefresh = null;
          await phone.setOptIn(accountId, false);
          if (identity != _identity) return;
          try {
            await api.request('DELETE', '/v1/push-device');
            if (identity == _identity) notificationActive = false;
          } finally {
            await phone.deactivate();
            if (identity == _identity) _phoneWasUsed = false;
          }
        }
      } catch (_) {
        if (identity == _identity) {
          notificationError =
              'Telefon bildirimi ayarı değiştirilemedi. Tekrar deneyin.';
        }
      } finally {
        if (identity == _identity) {
          notificationBusy = false;
          _notify();
        }
      }
    });
  }

  void _stopPhoneNotifications({required bool deactivate}) {
    unawaited(_tokenRefresh?.cancel());
    _tokenRefresh = null;
    final phone = phoneNotifications;
    if (deactivate && phone != null && _phoneWasUsed) {
      unawaited(
        _queuePhone(() async {
          try {
            await phone.deactivate();
          } catch (_) {
            // The server also removes the registration when the session ends.
          }
        }),
      );
    }
    _phoneWasUsed = false;
    notificationAvailable = false;
    notificationActive = false;
    notificationBusy = false;
    notificationError = null;
  }

  Future<void> _watchMessages(int identity, Completer<void> stop) async {
    String? cursor;
    while (identity == _identity && !stop.isCompleted) {
      final request = _messageRequest = Completer<void>();
      try {
        final next = await api.waitForMessageUpdate(cursor, request.future);
        if (identity != _identity || stop.isCompleted) return;
        if (next != cursor) {
          // Refresh even on the first cursor, covering the gap after initial login.
          final before = _refreshRevision;
          await refresh();
          if (_refreshRevision == before) {
            throw const ApiFailure('Mesajlar yenilenemedi.');
          }
          cursor = next;
        }
      } catch (failure) {
        if (identity != _identity || stop.isCompleted) return;
        if (failure is ApiFailure) {
          if (failure.status == 401) {
            _clear();
            unawaited(_forgetSavedSession());
            error = 'Oturum sona erdi. Yeniden giriş yapın.';
            _notify();
            return;
          }
          if (failure.status == 404 || failure.status == 405) return;
        }
        await Future.any<void>([
          stop.future,
          Future<void>.delayed(const Duration(seconds: 2)),
        ]);
      } finally {
        if (!request.isCompleted) request.complete();
        if (identical(_messageRequest, request)) _messageRequest = null;
      }
    }
  }

  void _stopWatchingMessages() {
    _messageWatch?.complete();
    _messageWatch = null;
    final request = _messageRequest;
    _messageRequest = null;
    if (request != null && !request.isCompleted) request.complete();
  }

  Future<bool> _forgetSavedSession() async {
    if (!canRememberSession) return true;
    try {
      await sessionStorage!.clear();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    final identity = _identity;
    final removed = !canRememberSession || await _forgetSavedSession();
    if (identity != _identity) return;
    if (!removed) {
      try {
        await api.request('POST', '/v1/auth/logout');
      } on ApiFailure catch (failure) {
        if (failure.status != 401) {
          error =
              'Çıkış tamamlanamadı. Bağlantıyı kontrol edip tekrar deneyin.';
          _notify();
          return;
        }
      }
      if (identity == _identity) _clear();
      return;
    }
    final request = api.token != null
        ? api.request('POST', '/v1/auth/logout')
        : null;
    _clear();
    try {
      await request;
    } catch (_) {
      /* Sunucu oturumunun ayrıca süre sınırı vardır. */
    }
  }

  void _clear() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    ++_identity;
    ++_selection;
    _timer?.cancel();
    _stopWatchingMessages();
    _stopPhoneNotifications(deactivate: true);
    _cancelRefresh();
    api.token = null;
    account = null;
    relationships = [];
    clinics = [];
    selected = null;
    refreshedAt = null;
    syncError = null;
    busy = false;
    error = null;
    _notify();
  }

  void _cancelRefresh() {
    final previous = _refreshFinished;
    _refreshFinished = null;
    if (previous != null && !previous.isCompleted) previous.complete();
  }

  Future<void> refresh({bool silent = false}) async {
    if (account == null) return;
    final identity = _identity;
    final previous = _refreshFinished;
    if (previous != null) {
      if (silent) return;
      await previous.future;
      if (identity == _identity && account != null) await refresh();
      return;
    }
    final finished = _refreshFinished = Completer<void>();
    final selection = _selection;
    final selectedId = selected?.id;
    try {
      final results = await Future.wait([
        api.request('GET', '/v1/relationships'),
        api.request('GET', '/v1/clinics'),
        api.request('GET', '/v1/auth/me'),
      ]);
      if (identity != _identity) return;
      if (results[0] is! List || results[1] is! List || results[2] is! Map) {
        throw const ApiFailure('Sunucudan geçerli takip bilgisi alınamadı.');
      }
      final refreshedRelationships = records(results[0])
          .map(Care.fromJson)
          .where((care) => !ftrOnly || care.specialty == 'physiotherapy')
          .toList();
      final refreshedClinics = records(results[1])
          .where((clinic) => !ftrOnly || clinic['specialty'] == 'physiotherapy')
          .toList();
      final refreshedAccount = Account.fromJson(
        Map<String, dynamic>.from(results[2]),
      );
      if (refreshedAccount.id != account?.id) {
        throw const ApiFailure('Oturum bilgisi doğrulanamadı.');
      }
      relationships = refreshedRelationships;
      clinics = refreshedClinics;
      account = refreshedAccount;
      if (selectedId != null && selection == _selection) {
        final current = relationships.where(
          (care) => care.id == selectedId && care.canOpen,
        );
        if (current.isEmpty) {
          selected = null;
          ++_selection;
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
        } else {
          try {
            final detail = await api.request(
              'GET',
              '/v1/relationships/$selectedId',
            );
            if (identity == _identity && selection == _selection) {
              selected = Care.fromJson(Map<String, dynamic>.from(detail));
            }
          } on ApiFailure catch (e) {
            if (e.status != 403 && e.status != 404) rethrow;
            if (identity == _identity && selection == _selection) {
              selected = null;
              ++_selection;
              relationships.removeWhere((care) => care.id == selectedId);
              PaintingBinding.instance.imageCache.clear();
              PaintingBinding.instance.imageCache.clearLiveImages();
            }
          }
        }
      }
      if (identity != _identity) return;
      refreshedAt = DateTime.now();
      _refreshRevision++;
      syncError = null;
    } on ApiFailure catch (e) {
      if (identity == _identity) {
        if (e.status == 401) {
          _clear();
          unawaited(_forgetSavedSession());
          error = 'Oturum sona erdi. Yeniden giriş yapın.';
          _notify();
        } else {
          syncError = e.message;
        }
      }
    } catch (_) {
      if (identity == _identity) {
        syncError = 'Kayıtlar yenilenemedi. Tekrar deneyin.';
      }
    } finally {
      if (identical(_refreshFinished, finished)) _refreshFinished = null;
      if (!finished.isCompleted) finished.complete();
      if (identity == _identity) _notify();
    }
  }

  Future<void> selectCare(Care? care) async {
    final selection = ++_selection;
    final identity = _identity;
    selected = null;
    error = null;
    busy =
        care != null &&
        care.canOpen &&
        (!ftrOnly || care.specialty == 'physiotherapy');
    _notify();
    if (care == null || !busy) return;
    try {
      final result = await api.request('GET', '/v1/relationships/${care.id}');
      if (selection == _selection && identity == _identity) {
        selected = Care.fromJson(Map<String, dynamic>.from(result));
      }
    } catch (e) {
      if (selection == _selection && identity == _identity) {
        if (e is ApiFailure && e.status == 401) {
          _clear();
          unawaited(_forgetSavedSession());
          error = 'Oturum sona erdi. Yeniden giriş yapın.';
          _notify();
          return;
        }
        error = e.toString();
      }
    } finally {
      if (selection == _selection && identity == _identity) {
        busy = false;
        _notify();
      }
    }
  }

  Future<bool> write(
    String method,
    String path,
    Json body, {
    String? key,
  }) async {
    final identity = _identity;
    try {
      await api.request(method, path, body: body, key: key);
      if (identity != _identity) return false;
      error = null;
      await refresh();
      return identity == _identity && account != null;
    } catch (e) {
      if (identity == _identity) {
        if (e is ApiFailure && e.status == 401) {
          _clear();
          unawaited(_forgetSavedSession());
        }
        error = e.toString();
        _notify();
      }
      return false;
    }
  }

  void clearError() {
    error = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_identity;
    _timer?.cancel();
    _cancelRefresh();
    _stopWatchingMessages();
    _stopPhoneNotifications(deactivate: false);
    api.close();
    super.dispose();
  }
}
