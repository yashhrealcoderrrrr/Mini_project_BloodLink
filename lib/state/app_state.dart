import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/backend.dart';
import '../engine/actions.dart';
import '../engine/runner.dart';
import '../models/models.dart';
import '../util.dart';

/// A banner to show at the top of the app. [tab] is the tab to open when tapped (null = just dismiss).
class AppBannerEvent {
  final String title;
  final String text;
  final int? tab;
  final int durationMs;
  const AppBannerEvent({
    required this.title,
    required this.text,
    this.tab,
    this.durationMs = 7000,
  });
}

/// Tab indexes of the home shell.
class Tabs {
  static const int home = 0;
  static const int incoming = 1;
  static const int status = 2;
  static const int profile = 3;
}

class AppState extends ChangeNotifier {
  AppState(this.backend);

  final Backend backend;

  AppUser? _user;
  Profile? _profile;
  bool _authReady = false;
  bool _profileReady = false;
  bool _requestsReady = false;
  List<DonorResponse> _alerts = const [];
  List<BloodRequest> _myRequests = const [];

  int _tab = 0;
  String? _statusRequestId;

  /// Transient message shown by ToastHost.
  final ValueNotifier<String?> toast = ValueNotifier<String?>(null);
  final StreamController<AppBannerEvent?> _bannerCtl = StreamController<AppBannerEvent?>.broadcast();

  StreamSubscription<AppUser?>? _authSub;
  StreamSubscription<Profile?>? _profileSub;
  StreamSubscription<List<DonorResponse>>? _alertsSub;
  StreamSubscription<List<BloodRequest>>? _requestsSub;
  final Map<String, SearchRunner> _runners = {};
  final Set<String> _bannered = {};
  final Set<String> _reconciled = {};
  bool _reconciling = false;
  Timer? _toastTimer;
  bool _disposed = false;

  // ---- read access ----
  AppUser? get user => _user;
  Profile? get profile => _profile;
  bool get authReady => _authReady;
  bool get profileReady => _profileReady;
  bool get requestsReady => _requestsReady;
  List<DonorResponse> get alerts => _alerts;
  List<BloodRequest> get myRequests => _myRequests;
  int get tab => _tab;
  String? get statusRequestId => _statusRequestId;

  /// Stream of banner events; null means "hide the banner".
  Stream<AppBannerEvent?> get banners => _bannerCtl.stream;

  /// Alerts still waiting for an answer (notified or seen).
  List<DonorResponse> get pendingAlerts => _alerts.where((a) => a.isPending).toList();

  /// My first request that is still searching or matched.
  BloodRequest? get activeRequest {
    for (final r in _myRequests) {
      if (r.isOpen) return r;
    }
    return null;
  }

  bool get hasSearching => _myRequests.any((r) => r.status == 'searching');

  // ---- lifecycle ----
  void init() {
    _authSub = backend.authChanges().listen(
      _onAuth,
      onError: (Object e) {
        debugPrint('auth stream error: $e');
        _authReady = true;
        _notify();
      },
    );
  }

  void _onAuth(AppUser? u) {
    final changed = u?.uid != _user?.uid;
    if (changed) {
      _stopUserData();
      _resetUserState();
    }
    _user = u;
    _authReady = true;
    if (u != null && changed) _startUserData(u);
    _notify();
  }

  void _resetUserState() {
    _profile = null;
    _profileReady = false;
    _requestsReady = false;
    _alerts = const [];
    _myRequests = const [];
    _tab = 0;
    _statusRequestId = null;
    _bannered.clear();
    _reconciled.clear();
    _reconciling = false;
  }

  void _stopUserData() {
    _profileSub?.cancel();
    _alertsSub?.cancel();
    _requestsSub?.cancel();
    _profileSub = null;
    _alertsSub = null;
    _requestsSub = null;
    for (final r in _runners.values) {
      try {
        r.dispose();
      } catch (e) {
        debugPrint('runner dispose: $e');
      }
    }
    _runners.clear();
  }

  void _startUserData(AppUser u) {
    final uid = u.uid;
    _profileSub = backend.profile(uid).listen(
      (p) {
        _profile = p;
        _profileReady = true;
        _maybeReconcile();
        _notify();
      },
      onError: (Object e) {
        debugPrint('profile stream error: $e');
        _profileReady = true;
        showToast(errText(e, 'Could not load your profile.'));
        _notify();
      },
    );
    _alertsSub = backend.myAlerts(uid).listen(
      (a) {
        _alerts = a;
        _handleNewAlerts();
        _maybeReconcile();
        _notify();
      },
      onError: (Object e) => debugPrint('alerts stream error: $e'),
    );
    _requestsSub = backend.myRequests(uid).listen(
      (r) {
        _myRequests = r;
        _requestsReady = true;
        _syncRunners();
        _notify();
      },
      onError: (Object e) {
        debugPrint('requests stream error: $e');
        _requestsReady = true;
        _notify();
      },
    );
    if (backend.kind == 'firebase') {
      // fire and forget
      backend.enablePushNotifications(uid).then((_) {}, onError: (Object e) {
        debugPrint('push setup failed: $e');
      });
    }
  }

  // ---- matching runners: one per searching request ----
  void _syncRunners() {
    final want = <String>{};
    for (final r in _myRequests) {
      if (r.status == 'searching') want.add(r.id);
    }
    for (final id in _runners.keys.toList()) {
      if (!want.contains(id)) {
        final r = _runners.remove(id);
        try {
          r?.dispose();
        } catch (e) {
          debugPrint('runner dispose: $e');
        }
      }
    }
    for (final id in want) {
      if (_runners.containsKey(id)) continue;
      try {
        final runner = SearchRunner(backend, id);
        _runners[id] = runner;
        runner.start();
      } catch (e) {
        debugPrint('could not start search runner: $e');
        showToast('Could not start the search.');
      }
    }
  }

  // ---- donor side: start the 90 day lock for completed donations ----
  void _maybeReconcile() {
    final p = _profile;
    if (p == null || _reconciling) return;
    final todo = _alerts
        .where((a) => a.status == 'completed' && !a.donorAck && !_reconciled.contains(a.id))
        .toList();
    if (todo.isEmpty) return;
    for (final a in todo) {
      _reconciled.add(a.id);
    }
    _reconciling = true;
    _reconcile(p, todo);
  }

  Future<void> _reconcile(Profile p, List<DonorResponse> todo) async {
    try {
      await reconcileMyDonations(backend, p, todo);
    } catch (e) {
      debugPrint('reconcile failed: $e');
      for (final a in todo) {
        _reconciled.remove(a.id);
      }
    } finally {
      _reconciling = false;
    }
  }

  // ---- banners for new alerts ----
  void _handleNewAlerts() {
    for (final a in _alerts) {
      if (a.status != 'notified' || _bannered.contains(a.id)) continue;
      _bannered.add(a.id);
      if (_tab != Tabs.incoming) {
        showBanner(
          '${a.group} blood needed, ${kmText(a.dist)} km away',
          '${a.hospital.name}. Tap to respond.',
          tab: Tabs.incoming,
          ms: 9000,
        );
      }
      try {
        HapticFeedback.heavyImpact();
      } catch (_) {
        // ignore
      }
    }
  }

  // ---- UI helpers ----
  void showBanner(String title, String text, {int? tab, int ms = 7000}) {
    if (_disposed) return;
    _bannerCtl.add(AppBannerEvent(title: title, text: text, tab: tab, durationMs: ms));
  }

  void clearBanner() {
    if (_disposed) return;
    _bannerCtl.add(null);
  }

  void showToast(String msg) {
    if (_disposed) return;
    _toastTimer?.cancel();
    toast.value = msg;
    _toastTimer = Timer(const Duration(milliseconds: 3200), () {
      if (!_disposed) toast.value = null;
    });
  }

  void goTab(int i) {
    if (_tab == i) return;
    _tab = i;
    _notify();
  }

  /// Switches to the Status tab showing [requestId] (null = latest request).
  void openStatus(String? requestId) {
    _statusRequestId = requestId;
    _tab = Tabs.status;
    _notify();
  }

  Future<void> signOut() async {
    clearBanner();
    await backend.signOut();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    _stopUserData();
    _toastTimer?.cancel();
    _bannerCtl.close();
    toast.dispose();
    super.dispose();
  }
}
