import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../data/api.dart';
import '../data/demo_accounts.dart';
import '../domain/models.dart';

class Workspace extends ChangeNotifier {
  Workspace(this.api, {this.scenarios = const []});
  final Api api;
  final List<DemoScenario> scenarios;
  bool get isDemo => scenarios.isNotEmpty;
  Account? account;
  List<Care> relationships = [];
  List<Json> clinics = [];
  Care? selected;
  String? error;
  bool busy = false;
  DateTime? refreshedAt;
  Timer? _timer;
  int _identity = 0;
  int _selection = 0;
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

  Future<void> signIn(
    String email,
    String password, {
    String? name,
    String? invitation,
  }) async {
    busy = true;
    error = null;
    _notify();
    final identity = ++_identity;
    try {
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
      account = Account.fromJson(Map<String, dynamic>.from(result['user']));
      await refresh();
      _timer?.cancel();
      _timer = Timer.periodic(
        const Duration(seconds: 12),
        (_) => refresh(silent: true),
      );
    } catch (e) {
      if (identity == _identity) error = e.toString();
    } finally {
      if (identity == _identity) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> signOut() async {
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
      relationships = records(results[0]).map(Care.fromJson).toList();
      clinics = records(results[1]);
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
      error = null;
    } on ApiFailure catch (e) {
      if (identity == _identity) {
        if (e.status == 401) {
          _clear();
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
    if (care == null || !care.canOpen) return;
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
        if (e is ApiFailure && e.status == 401) _clear();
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
    api.close();
    super.dispose();
  }
}
