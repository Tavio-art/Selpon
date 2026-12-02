import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Shares the live, per-user sales feeds used by dashboard, orders and
/// transactions instead of opening a separate Firestore listener per screen.
///
/// [watchCurrentYearOrders] / [watchCredits] return the same broadcast streams
/// for every caller, and replay the latest snapshot to late listeners.
class SalesDataStore {
  SalesDataStore._();

  static final SalesDataStore instance = SalesDataStore._();
  static const Duration _initialLoadTimeout = Duration(seconds: 20);

  _SalesDataFeed? _feed;
  StreamSubscription<User?>? _authSubscription;
  String? _uid;

  final StreamController<QuerySnapshot<Map<String, dynamic>>> _ordersOut =
      StreamController<QuerySnapshot<Map<String, dynamic>>>.broadcast();
  final StreamController<QuerySnapshot<Map<String, dynamic>>> _creditsOut =
      StreamController<QuerySnapshot<Map<String, dynamic>>>.broadcast();

  QuerySnapshot<Map<String, dynamic>>? _lastOrders;
  QuerySnapshot<Map<String, dynamic>>? _lastCredits;
  Object? _ordersError;
  Object? _creditsError;
  bool _started = false;
  Timer? _authInitialTimeout;

  void _ensureStarted() {
    if (_started) return;
    _started = true;
    _authInitialTimeout = Timer(_initialLoadTimeout, () {
      if (_feed != null || _uid != null || !_started) return;
      final error = TimeoutException(
        'Timed out waiting for Firebase authentication.',
        _initialLoadTimeout,
      );
      debugPrint('[SalesDataStore] $error');
      _ordersError = error;
      _creditsError = error;
      if (!_ordersOut.isClosed) {
        _ordersOut.addError(error, StackTrace.current);
      }
      if (!_creditsOut.isClosed) {
        _creditsOut.addError(error, StackTrace.current);
      }
    });
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      (user) {
        _authInitialTimeout?.cancel();
        _authInitialTimeout = null;
        _onAuthUser(user);
      },
      onError: (Object error, StackTrace stackTrace) {
        _authInitialTimeout?.cancel();
        _authInitialTimeout = null;
        debugPrint('[SalesDataStore] Authentication state failed: $error');
        _ordersError = error;
        _creditsError = error;
        if (!_ordersOut.isClosed) {
          _ordersOut.addError(error, stackTrace);
        }
        if (!_creditsOut.isClosed) {
          _creditsOut.addError(error, stackTrace);
        }
      },
    );
  }

  void _onAuthUser(User? user) {
    _authInitialTimeout?.cancel();
    _authInitialTimeout = null;
    final uid = user?.uid;
    if (uid == null || uid.isEmpty) {
      _disposeFeed();
      _uid = null;
      _lastOrders = null;
      _lastCredits = null;
      _ordersError = StateError('Sign in to load orders.');
      _creditsError = StateError('Sign in to load credits.');
      if (!_ordersOut.isClosed) {
        _ordersOut.addError(_ordersError!, StackTrace.current);
      }
      if (!_creditsOut.isClosed) {
        _creditsOut.addError(_creditsError!, StackTrace.current);
      }
      return;
    }

    if (_uid == uid && _feed != null) return;
    _uid = uid;
    _attachFeed(uid);
  }

  void _attachFeed(String uid) {
    _disposeFeed();
    _lastOrders = null;
    _lastCredits = null;
    _ordersError = null;
    _creditsError = null;

    final manilaNow = DateTime.now().toUtc().add(const Duration(hours: 8));
    final feed = _SalesDataFeed(
      firestore: FirebaseFirestore.instance,
      userId: uid,
      year: manilaNow.year,
      onOrders: (snapshot) {
        _lastOrders = snapshot;
        _ordersError = null;
        if (!_ordersOut.isClosed) _ordersOut.add(snapshot);
      },
      onOrdersError: (error, stackTrace) {
        _ordersError = error;
        debugPrint('[SalesDataStore] Orders feed failed: $error');
        if (!_ordersOut.isClosed) {
          _ordersOut.addError(error, stackTrace);
        }
      },
      onCredits: (snapshot) {
        _lastCredits = snapshot;
        _creditsError = null;
        if (!_creditsOut.isClosed) _creditsOut.add(snapshot);
      },
      onCreditsError: (error, stackTrace) {
        _creditsError = error;
        debugPrint('[SalesDataStore] Credits feed failed: $error');
        if (!_creditsOut.isClosed) {
          _creditsOut.addError(error, stackTrace);
        }
      },
    );
    _feed = feed;
    feed.start();
  }

  void _disposeFeed() {
    final feed = _feed;
    _feed = null;
    if (feed != null) unawaited(feed.dispose());
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _bindOut({
    required Stream<QuerySnapshot<Map<String, dynamic>>> source,
    required QuerySnapshot<Map<String, dynamic>>? Function() latest,
    required Object? Function() latestError,
  }) {
    late final StreamController<QuerySnapshot<Map<String, dynamic>>> local;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;

    local = StreamController<QuerySnapshot<Map<String, dynamic>>>.broadcast(
      onListen: () {
        final cached = latest();
        final error = latestError();
        if (cached != null) {
          local.add(cached);
        } else if (error != null) {
          local.addError(error, StackTrace.current);
        }
        sub ??= source.listen(local.add, onError: local.addError);
      },
      onCancel: () {
        if (!local.hasListener) {
          final active = sub;
          sub = null;
          if (active != null) unawaited(active.cancel());
        }
      },
    );
    return local.stream;
  }

  /// Broadcast stream of current-year orders. Safe for multiple listeners.
  Stream<QuerySnapshot<Map<String, dynamic>>> watchCurrentYearOrders() {
    _ensureStarted();
    // Kick auth if already signed in and no feed yet (authStateChanges
    // may already have emitted before we subscribed).
    final current = FirebaseAuth.instance.currentUser;
    if (current != null && _feed == null) {
      _onAuthUser(current);
    }
    return _bindOut(
      source: _ordersOut.stream,
      latest: () => _lastOrders,
      latestError: () => _ordersError,
    );
  }

  /// Broadcast stream of credits. Safe for multiple listeners.
  Stream<QuerySnapshot<Map<String, dynamic>>> watchCredits() {
    _ensureStarted();
    final current = FirebaseAuth.instance.currentUser;
    if (current != null && _feed == null) {
      _onAuthUser(current);
    }
    return _bindOut(
      source: _creditsOut.stream,
      latest: () => _lastCredits,
      latestError: () => _creditsError,
    );
  }

  Future<void> refreshCurrentYearOrders() async {
    _ensureStarted();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && _feed == null) {
      _onAuthUser(FirebaseAuth.instance.currentUser);
    }
    await _feed?.refreshOrders();
  }

  Future<void> retryCurrentYearOrders() async {
    _ensureStarted();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      final error = StateError('Sign in to load orders.');
      _ordersError = error;
      if (!_ordersOut.isClosed) {
        _ordersOut.addError(error, StackTrace.current);
      }
      return;
    }
    _onAuthUser(user);
    await _feed?.retryOrders();
  }

  /// Call during logout before navigation so screens stop seeing stale data.
  Future<void> clearForLogout() async {
    _authInitialTimeout?.cancel();
    _authInitialTimeout = null;
    final authSub = _authSubscription;
    _authSubscription = null;
    _started = false;
    if (authSub != null) await authSub.cancel();
    final feed = _feed;
    _feed = null;
    if (feed != null) await feed.dispose();
    _uid = null;
    _lastOrders = null;
    _lastCredits = null;
    _ordersError = null;
    _creditsError = null;
  }
}

class _SalesDataFeed {
  _SalesDataFeed({
    required this._firestore,
    required this.userId,
    required this.year,
    required this.onOrders,
    required this.onOrdersError,
    required this.onCredits,
    required this.onCreditsError,
  }) {
    final yearStartUtc = DateTime.utc(year).subtract(const Duration(hours: 8));
    final nextYearStartUtc = DateTime.utc(year + 1)
        .subtract(const Duration(hours: 8));
    _ordersQuery = _firestore
        .collection('orders')
        .where('userId', isEqualTo: userId)
        .where(
          'createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(yearStartUtc),
        )
        .where('createdAt', isLessThan: Timestamp.fromDate(nextYearStartUtc))
        .orderBy('createdAt', descending: true);
    _creditsQuery = _firestore
        .collection('credits')
        .where('userId', isEqualTo: userId)
        .limit(100);
  }

  final FirebaseFirestore _firestore;
  final String userId;
  final int year;
  final void Function(QuerySnapshot<Map<String, dynamic>> snapshot) onOrders;
  final void Function(Object error, StackTrace stackTrace) onOrdersError;
  final void Function(QuerySnapshot<Map<String, dynamic>> snapshot) onCredits;
  final void Function(Object error, StackTrace stackTrace) onCreditsError;

  late final Query<Map<String, dynamic>> _ordersQuery;
  late final Query<Map<String, dynamic>> _creditsQuery;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _ordersSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _creditsSubscription;
  Timer? _ordersInitialTimeout;
  Timer? _creditsInitialTimeout;
  bool _ordersReceived = false;
  bool _creditsReceived = false;

  void start() {
    _listenOrders();
    _listenCredits();
  }

  void _listenOrders() {
    if (_ordersSubscription != null) return;
    _ordersInitialTimeout?.cancel();
    _ordersReceived = false;
    _ordersInitialTimeout = Timer(SalesDataStore._initialLoadTimeout, () {
      if (_ordersReceived) return;
      final error = TimeoutException(
        'Timed out waiting for orders from Firestore.',
        SalesDataStore._initialLoadTimeout,
      );
      debugPrint('[SalesDataStore] $error');
      onOrdersError(error, StackTrace.current);
    });

    _ordersSubscription = _ordersQuery
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            _ordersReceived = true;
            _ordersInitialTimeout?.cancel();
            onOrders(snapshot);
          },
          onError: (Object error, StackTrace stackTrace) {
            _ordersInitialTimeout?.cancel();
            onOrdersError(error, stackTrace);
          },
        );
  }

  void _listenCredits() {
    _creditsInitialTimeout?.cancel();
    _creditsReceived = false;
    _creditsInitialTimeout = Timer(SalesDataStore._initialLoadTimeout, () {
      if (_creditsReceived) return;
      final error = TimeoutException(
        'Timed out waiting for credits from Firestore.',
        SalesDataStore._initialLoadTimeout,
      );
      debugPrint('[SalesDataStore] $error');
      onCreditsError(error, StackTrace.current);
    });

    _creditsSubscription?.cancel();
    _creditsSubscription = _creditsQuery
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            _creditsReceived = true;
            _creditsInitialTimeout?.cancel();
            onCredits(snapshot);
          },
          onError: (Object error, StackTrace stackTrace) {
            _creditsInitialTimeout?.cancel();
            onCreditsError(error, stackTrace);
          },
        );
  }

  Future<void> refreshOrders() async {
    await _ordersQuery
        .get(const GetOptions(source: Source.server))
        .timeout(SalesDataStore._initialLoadTimeout);
  }

  Future<void> retryOrders() async {
    final previousSubscription = _ordersSubscription;
    _ordersSubscription = null;
    if (previousSubscription != null) await previousSubscription.cancel();
    _listenOrders();
    await refreshOrders();
  }

  Future<void> dispose() async {
    _ordersInitialTimeout?.cancel();
    _creditsInitialTimeout?.cancel();
    final orders = _ordersSubscription;
    final credits = _creditsSubscription;
    _ordersSubscription = null;
    _creditsSubscription = null;
    if (orders != null) await orders.cancel();
    if (credits != null) await credits.cancel();
  }
}
