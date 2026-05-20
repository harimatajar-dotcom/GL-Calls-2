import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/country_codes.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/services/app_version_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/usecases/usecase.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import '../../domain/usecases/check_auth_usecase.dart';
import '../../domain/usecases/get_cached_user_usecase.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

class AuthProvider extends ChangeNotifier {
  final LoginUseCase loginUseCase;
  final LogoutUseCase logoutUseCase;
  final CheckAuthUseCase checkAuthUseCase;
  final GetCachedUserUseCase getCachedUserUseCase;

  AuthProvider({
    required this.loginUseCase,
    required this.logoutUseCase,
    required this.checkAuthUseCase,
    required this.getCachedUserUseCase,
  });

  AuthStatus _status = AuthStatus.initial;
  String? _errorMessage;
  UserEntity? _user;
  CountryCode _selectedCountry = CountryCodes.defaultCountry;

  // Getters
  AuthStatus get status => _status;
  String? get errorMessage => _errorMessage;
  UserEntity? get user => _user;
  CountryCode get selectedCountry => _selectedCountry;
  bool get isLoading => _status == AuthStatus.loading;
  bool get isAuthenticated => _status == AuthStatus.authenticated;

  void setSelectedCountry(CountryCode country) {
    _selectedCountry = country;
    notifyListeners();
  }

  Future<void> checkAuthStatus() async {
    try {
      final isLoggedIn = await checkAuthUseCase(const NoParams());
      if (isLoggedIn) {
        _user = await getCachedUserUseCase(const NoParams());
        _status = AuthStatus.authenticated;
      } else {
        _status = AuthStatus.unauthenticated;
      }
      notifyListeners();
    } catch (e) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    }
  }

  Future<bool> login({
    required String phoneNumber,
    required String password,
  }) async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      // Legacy API takes phone with country code, e.g. +919876543210.
      final identifier = '${_selectedCountry.dialCode}$phoneNumber';

      // Persist selected dial code so background sync isolates can
      // include it in call-sync payloads.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('country_code', _selectedCountry.dialCode);
      await prefs.setString('country_iso', _selectedCountry.code);

      _user = await loginUseCase(
        LoginParams(
          phoneNumber: identifier,
          password: password,
        ),
      );

      // Post tracking info to app-users API (non-blocking)
      if (_user != null) {
        unawaited(AppVersionService.postUserDetails(
          name: _user!.name,
          email: _user!.email,
          mobile: identifier,
          vendorId: _user!.vendorId,
        ));
      }

      _status = AuthStatus.authenticated;
      notifyListeners();

      await NotificationService.addWelcomeNotification(_user?.name ?? 'User');

      return true;
    } on AuthenticationException catch (e) {
      _status = AuthStatus.error;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on NetworkException catch (e) {
      _status = AuthStatus.error;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on ServerException catch (e) {
      _status = AuthStatus.error;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _status = AuthStatus.error;
      _errorMessage = 'An unexpected error occurred';
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await logoutUseCase(const NoParams());
      _user = null;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    } catch (e) {
      _user = null;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
