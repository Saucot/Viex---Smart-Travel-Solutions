import 'package:flutter/foundation.dart';

import '../models/user_itinerary.dart';
import '../services/itinerary_service.dart';
import 'auth_controller.dart';
import 'budget_controller.dart';

enum ItineraryStatus {
  signedOut,
  profileMissing,
  initial,
  loading,
  empty,
  loaded,
  error,
}

/// Coordina solo consulta/selección; no conoce ni invoca la Edge Function.
class ItineraryController extends ChangeNotifier {
  ItineraryController({
    required AuthController authController,
    required BudgetController budgetController,
    required ItineraryService itineraryService,
  }) : _auth = authController,
       _budget = budgetController,
       _service = itineraryService {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthController _auth;
  final BudgetController _budget;
  final ItineraryService _service;
  String? _authUserId;
  String? _profileId;
  int _version = 0;
  bool _disposed = false;
  ItineraryStatus _status = ItineraryStatus.signedOut;
  List<UserItinerary> _itineraries = const [];
  UserItinerary? _selected;
  String? _message;

  ItineraryStatus get status => _status;
  List<UserItinerary> get itineraries => _itineraries;
  UserItinerary? get selected => _selected;
  String? get message => _message;
  bool get canSimulate =>
      _status == ItineraryStatus.loaded &&
      _auth.status == AuthStatus.authenticated &&
      _auth.user?.id == _authUserId &&
      _auth.profile?.id == _profileId &&
      _auth.profile?.authId == _authUserId &&
      _selected != null &&
      _selected!.ownerProfileId == _profileId &&
      _selected!.canRequestSimulation &&
      _budget.selectedItineraryId == _selected!.id;
  bool get canLoad =>
      _authUserId != null &&
      _profileId != null &&
      _status != ItineraryStatus.loading;

  void _clearSelection() {
    _selected = null;
    _budget.selectItinerary(null);
    if (_budget.simulation != null ||
        _budget.isSimulating ||
        _budget.simulationError != null) {
      _budget.discardSimulation();
    }
  }

  void _onAuthChanged() {
    if (_disposed) return;
    final user = _auth.user;
    final profile = _auth.profile;
    final ready =
        _auth.status == AuthStatus.authenticated &&
        user != null &&
        profile != null &&
        profile.authId == user.id;
    final nextUser = ready ? user.id : null;
    final nextProfile = ready ? profile.id : null;
    if (ready && _authUserId == nextUser && _profileId == nextProfile) return;
    ++_version;
    _authUserId = nextUser;
    _profileId = nextProfile;
    _itineraries = const [];
    _message = null;
    _clearSelection();
    _status = ready
        ? ItineraryStatus.initial
        : _auth.status == AuthStatus.profileMissing
        ? ItineraryStatus.profileMissing
        : ItineraryStatus.signedOut;
    notifyListeners();
  }

  Future<void> load() async {
    if (_disposed || !canLoad) return;
    final version = ++_version;
    final profileId = _profileId!;
    _clearSelection();
    _itineraries = const [];
    _message = null;
    _status = ItineraryStatus.loading;
    notifyListeners();
    try {
      if (await _auth.validAccessToken() == null) {
        throw const ItineraryServiceException(ItineraryFailure.session);
      }
      if (!_isCurrent(version)) return;
      final result = await _service.listOwnItineraries();
      if (!_isCurrent(version)) return;
      if (result.any((item) => item.ownerProfileId != profileId) ||
          result.map((item) => item.id).toSet().length != result.length) {
        throw const ItineraryServiceException(ItineraryFailure.invalidResponse);
      }
      _itineraries = List.unmodifiable(result);
      _status = result.isEmpty ? ItineraryStatus.empty : ItineraryStatus.loaded;
      notifyListeners();
    } catch (error) {
      if (!_isCurrent(version)) return;
      _message = safeItineraryException(error).message;
      _status = ItineraryStatus.error;
      notifyListeners();
    }
  }

  bool selectItinerary(String? id) {
    if (_disposed || _status != ItineraryStatus.loaded) return false;
    if (id == null) {
      _clearSelection();
    } else {
      final matches = _itineraries.where((item) => item.id == id);
      if (matches.isEmpty || !matches.first.canRequestSimulation) return false;
      _selected = matches.first;
      _budget.selectItinerary(id, contentRevision: _selected!.contentRevision);
    }
    notifyListeners();
    return true;
  }

  bool _isCurrent(int version) => !_disposed && version == _version;

  @override
  void dispose() {
    _disposed = true;
    ++_version;
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
