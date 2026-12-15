import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

abstract class AppLockRepository {
  Future<bool> isLockAvailable();
  Future<bool> authenticate({required String reason});
}

/// Uses the device's biometric sensor (fingerprint / face) or device PIN /
/// pattern / password (`biometricOnly: false`) to protect Miúdo.
class AppLockService implements AppLockRepository {
  AppLockService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isLockAvailable() async {
    if (kIsWeb) {
      return false;
    }
    try {
      final supported = await _auth.isDeviceSupported();
      final canBiometrics = await _auth.canCheckBiometrics;
      return supported || canBiometrics;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    if (kIsWeb) {
      return true;
    }
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

/// Used in widget tests so tests don't depend on host biometric hardware.
class DisabledAppLockRepository implements AppLockRepository {
  const DisabledAppLockRepository();

  @override
  Future<bool> isLockAvailable() async => false;

  @override
  Future<bool> authenticate({required String reason}) async => true;
}
