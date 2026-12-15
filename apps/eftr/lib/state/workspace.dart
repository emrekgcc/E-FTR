import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../data/api.dart';
import '../data/demo_accounts.dart';
import '../data/session_storage.dart';
import '../domain/models.dart';

class Workspace extends ChangeNotifier {
  Workspace(
    this.api, {
    this.scenarios = const [],
    this.sessionStorage,
    this.liveMessages = false,
    this.ftrOnly = false,
  });
  final Api api;
  final List<DemoScenario> scenarios;
  final SessionStorage? sessionStorage;
  final bool liveMessages;
  final bool ftrOnly;
  bool get isDemo => scenarios.isNotEmpty;
  bool get canRememberSession => !isDemo && sessionStorage != null;
  Account? account;
  List<Care> relationships = [];
  int get unreadMessages =>
      relationships.fold(0, (total, care) => total + care.unread);
  List<Json> clinics = [];
  Care? selected;
  String? error;
  bool busy = false;
  DateTime? refreshedAt;
  Timer? _timer;
  Completer<void>? _messageWatch;
  Completer<void>? _messageRequest;
  int _identity = 0;
  int _selection = 0;
  int _refreshRevision = 0;
  bool _refreshing = false;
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
    api.token = null;
    account = null;
    relationships = [];
    clinics = [];
    selected = null;
    refreshedAt = null;
    busy = false;
    error = null;
    _notify();
  }

  Future<void> refresh({bool silent = false}) async {
    if (account == null) return;
    if (_refreshing) {
      if (silent) return;
      await _refreshFinished?.future;
      if (account != null) await refresh();
      return;
    }
    _refreshing = true;
    _refreshFinished = Completer<void>();
    final identity = _identity;
    final selection = _selection;
    final selectedId = selected?.id;
    try {
      final results = await Future.wait([
        api.request('GET', '/v1/relationships'),
        api.request('GET', '/v1/clinics'),
        api.request('GET', '/v1/auth/me'),
      ]);
      if (identity != _identity) return;
      relationships = records(results[0])
          .map(Care.fromJson)
          .where((care) => !ftrOnly || care.specialty == 'physiotherapy')
          .toList();
      clinics = records(results[1])
          .where((clinic) => !ftrOnly || clinic['specialty'] == 'physiotherapy')
          .toList();
      account = Account.fromJson(Map<String, dynamic>.from(results[2]));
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
      error = null;
    } on ApiFailure catch (e) {
      if (identity == _identity) {
        if (e.status == 401) {
          _clear();
          unawaited(_forgetSavedSession());
          error = 'Oturum sona erdi. Yeniden giriş yapın.';
        } else if (!silent || error == null) {
          error = e.message;
        }
      }
    } catch (_) {
      if (identity == _identity) {
        error = 'Kayıtlar yenilenemedi. Tekrar deneyin.';
      }
    } finally {
      _refreshing = false;
      _refreshFinished?.complete();
      _notify();
    }
  }

  Future<void> selectCare(Care? care) async {
    final selection = ++_selection;
    final identity = _identity;
    selected = null;
    error = null;
    _notify();
    if (care == null ||
        !care.canOpen ||
        (ftrOnly && care.specialty != 'physiotherapy')) {
      return;
    }
    busy = true;
    _notify();
    try {
      final result = await api.request('GET', '/v1/relationships/${care.id}');
      if (selection == _selection && identity == _identity) {
        selected = Care.fromJson(Map<String, dynamic>.from(result));
      }
    } catch (e) {
      if (selection == _selection && identity == _identity) {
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
      await refresh();
      return true;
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
    _stopWatchingMessages();
    api.close();
    super.dispose();
  }
}
