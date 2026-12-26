import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/family.dart';
import '../models/user_device.dart';
import '../models/user_profile.dart';
import '../utils/currency_utils.dart';

class AuthFamilyException implements Exception {
  const AuthFamilyException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AuthFamilyRepository {
  ValueListenable<bool> get isRegistering;
  Stream<User?> get authStateChanges;
  User? get currentUser;

  Stream<UserProfile?> watchUserProfile(String uid);
  Stream<Family?> watchFamily(String familyId);
  Stream<List<FamilyMember>> watchFamilyMembers(String familyId);
  Stream<List<UserDevice>> watchUserDevices(String uid);

  Future<void> signIn({
    required String email,
    required String password,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> registerAndCreateFamily({
    required String name,
    required String email,
    required String password,
    String? familyName,
  });

  Future<void> registerAndJoinFamily({
    required String name,
    required String email,
    required String password,
    required String inviteCode,
  });

  Future<void> createFamilyForCurrentUser({
    required String name,
    required String email,
    String? familyName,
  });

  Future<void> joinFamilyForCurrentUser({
    required String name,
    required String email,
    required String inviteCode,
  });

  Future<void> saveUserProfileSetup({
    required UserProfile currentProfile,
    required String deviceName,
    required String photoBase64,
    required IncomeFrequency incomeFrequency,
    required int incomeCents,
    String? updatedName,
    String whatsappPhone = '',
    int workDaysPerPeriod = 0,
    int paydayOfWeek = 0,
    int paydayOfMonth = 0,
  });

  Future<void> toggleMissedWorkDate({
    required UserProfile currentProfile,
    required DateTime date,
  });

  Future<void> markTutorialCompleted({required String uid});

  Future<void> saveFamilyFinancialSetup({
    required String familyId,
    required int emergencyReserveMonthlyCents,
    required int groceryBudgetMonthlyCents,
    required int minWeeklyFreeCents,
  });

  Future<void> updateFamilyName({
    required String familyId,
    required String inviteCode,
    required String newName,
  });

  Future<void> updateFamilySplit({
    required String familyId,
    required String splitMode,
    required Map<String, int> memberSplitPercents,
  });

  Future<void> updateNextMonthReservePercent({
    required String familyId,
    required int percent,
  });

  Future<void> signOut();
}

class AuthFamilyService implements AuthFamilyRepository {
  AuthFamilyService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final ValueNotifier<bool> _isRegistering = ValueNotifier<bool>(false);

  // Unambiguous uppercase alphanumeric characters (excludes 0, O, 1, I).
  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const int _inviteCodeLength = 6;

  @override
  ValueListenable<bool> get isRegistering => _isRegistering;

  @override
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  @override
  User? get currentUser => _auth.currentUser;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _db.collection('users');

  CollectionReference<Map<String, dynamic>> get _familiesRef =>
      _db.collection('families');

  CollectionReference<Map<String, dynamic>> get _invitesRef =>
      _db.collection('family_invites');

  @override
  Stream<UserProfile?> watchUserProfile(String uid) {
    return _usersRef
        .doc(uid)
        .snapshots()
        .map((snapshot) {
          if (!snapshot.exists) {
            return null;
          }
          return UserProfile.fromFirestore(snapshot);
        })
        .asBroadcastStream();
  }

  @override
  Stream<Family?> watchFamily(String familyId) {
    return _familiesRef
        .doc(familyId)
        .snapshots()
        .map((snapshot) {
          if (!snapshot.exists) {
            return null;
          }
          return Family.fromFirestore(snapshot);
        })
        .asBroadcastStream();
  }

  @override
  Stream<List<FamilyMember>> watchFamilyMembers(String familyId) {
    return _familiesRef
        .doc(familyId)
        .collection('members')
        .snapshots()
        .map((snapshot) {
          final members = snapshot.docs
              .map(FamilyMember.fromFirestore)
              .toList(growable: true);
          members.sort((a, b) {
            if (a.isOwner != b.isOwner) {
              return a.isOwner ? -1 : 1;
            }
            return a.joinedAt.compareTo(b.joinedAt);
          });
          return members;
        })
        .asBroadcastStream();
  }

  @override
  Stream<List<UserDevice>> watchUserDevices(String uid) {
    return _usersRef
        .doc(uid)
        .collection('devices')
        .snapshots()
        .map((snapshot) {
          final devices = snapshot.docs
              .map(UserDevice.fromFirestore)
              .toList(growable: true);
          devices.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          return devices;
        })
        .asBroadcastStream();
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    try {
      await _auth.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFamilyException(_translateAuthError(e));
    } catch (_) {
      throw const AuthFamilyException(
        'Não foi possível entrar agora. Verifique sua conexão e tente novamente.',
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) {
      throw const AuthFamilyException(
        'Informe seu e-mail para enviarmos o link de recuperação.',
      );
    }
    try {
      await _auth.sendPasswordResetEmail(email: cleanEmail);
    } on FirebaseAuthException catch (e) {
      throw AuthFamilyException(_translateAuthError(e));
    } catch (_) {
      throw const AuthFamilyException(
        'Não foi possível enviar o e-mail de recuperação agora.',
      );
    }
  }

  @override
  Future<void> registerAndCreateFamily({
    required String name,
    required String email,
    required String password,
    String? familyName,
  }) async {
    final cleanName = _validateName(name);
    final cleanEmail = _validateEmail(email);
    final resolvedFamilyName = _resolveFamilyName(familyName, cleanName);

    UserCredential? credential;
    _isRegistering.value = true;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      await credential.user?.updateDisplayName(cleanName);

      await createFamilyForCurrentUser(
        name: cleanName,
        email: cleanEmail,
        familyName: resolvedFamilyName,
      );
    } on AuthFamilyException {
      await _rollbackCreatedUser(credential?.user);
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw AuthFamilyException(_translateAuthError(e));
    } on FirebaseException catch (e) {
      await _rollbackCreatedUser(credential?.user);
      throw AuthFamilyException(_translateFirestoreError(e));
    } catch (_) {
      await _rollbackCreatedUser(credential?.user);
      throw const AuthFamilyException(
        'Ocorreu um erro inesperado ao criar sua conta e família.',
      );
    } finally {
      _isRegistering.value = false;
    }
  }

  @override
  Future<void> registerAndJoinFamily({
    required String name,
    required String email,
    required String password,
    required String inviteCode,
  }) async {
    final cleanName = _validateName(name);
    final cleanEmail = _validateEmail(email);
    final cleanCode = normalizeInviteCode(inviteCode);

    if (cleanCode.length < 6 || cleanCode.length > 12) {
      throw const AuthFamilyException(
        'Informe um código de família válido (6 caracteres).',
      );
    }

    UserCredential? credential;
    _isRegistering.value = true;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      await credential.user?.updateDisplayName(cleanName);

      await joinFamilyForCurrentUser(
        name: cleanName,
        email: cleanEmail,
        inviteCode: cleanCode,
      );
    } on AuthFamilyException {
      await _rollbackCreatedUser(credential?.user);
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw AuthFamilyException(_translateAuthError(e));
    } on FirebaseException catch (e) {
      await _rollbackCreatedUser(credential?.user);
      throw AuthFamilyException(_translateFirestoreError(e));
    } catch (_) {
      await _rollbackCreatedUser(credential?.user);
      throw const AuthFamilyException(
        'Não foi possível entrar na família agora. Tente novamente.',
      );
    } finally {
      _isRegistering.value = false;
    }
  }

  @override
  Future<void> createFamilyForCurrentUser({
    required String name,
    required String email,
    String? familyName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFamilyException('Sessão expirada. Faça login novamente.');
    }

    final cleanName = _validateName(name);
    final cleanEmail = _validateEmail(email);
    final resolvedFamilyName = _resolveFamilyName(familyName, cleanName);

    final inviteCode = await _generateUniqueInviteCode();
    final familyRef = _familiesRef.doc();
    final inviteRef = _invitesRef.doc(inviteCode);
    final userRef = _usersRef.doc(user.uid);
    final memberRef = familyRef.collection('members').doc(user.uid);
    final now = FieldValue.serverTimestamp();

    final batch = _db.batch();

    batch.set(familyRef, <String, dynamic>{
      'name': resolvedFamilyName,
      'ownerId': user.uid,
      'inviteCode': inviteCode,
      'memberIds': <String>[user.uid],
      'setupCompleted': false,
      'createdAt': now,
      'updatedAt': now,
    });

    batch.set(inviteRef, <String, dynamic>{
      'code': inviteCode,
      'familyId': familyRef.id,
      'familyName': resolvedFamilyName,
      'ownerId': user.uid,
      'createdAt': now,
    });

    batch.set(userRef, <String, dynamic>{
      'uid': user.uid,
      'name': cleanName,
      'email': cleanEmail,
      'familyId': familyRef.id,
      'role': 'owner',
      'inviteCodeUsed': inviteCode,
      'profileCompleted': false,
      'createdAt': now,
      'updatedAt': now,
    });

    batch.set(memberRef, <String, dynamic>{
      'uid': user.uid,
      'name': cleanName,
      'email': cleanEmail,
      'role': 'owner',
      'joinedAt': now,
    });

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> joinFamilyForCurrentUser({
    required String name,
    required String email,
    required String inviteCode,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFamilyException('Sessão expirada. Faça login novamente.');
    }

    final cleanName = _validateName(name);
    final cleanEmail = _validateEmail(email);
    final cleanCode = normalizeInviteCode(inviteCode);

    if (cleanCode.length < 6 || cleanCode.length > 12) {
      throw const AuthFamilyException(
        'Informe um código de família válido (6 caracteres).',
      );
    }

    final DocumentSnapshot<Map<String, dynamic>> inviteSnap;
    try {
      inviteSnap = await _invitesRef.doc(cleanCode).get();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }

    if (!inviteSnap.exists) {
      throw AuthFamilyException(
        'Código de família "$cleanCode" não encontrado. Confira o código com quem criou a família.',
      );
    }

    final inviteData = inviteSnap.data() ?? <String, dynamic>{};
    final familyId = inviteData['familyId'] as String? ?? '';
    if (familyId.isEmpty) {
      throw const AuthFamilyException(
        'Este convite de família está inválido.',
      );
    }

    final familyRef = _familiesRef.doc(familyId);
    final userRef = _usersRef.doc(user.uid);
    final memberRef = familyRef.collection('members').doc(user.uid);
    final now = FieldValue.serverTimestamp();

    final batch = _db.batch();

    batch.set(userRef, <String, dynamic>{
      'uid': user.uid,
      'name': cleanName,
      'email': cleanEmail,
      'familyId': familyId,
      'role': 'member',
      'inviteCodeUsed': cleanCode,
      'profileCompleted': false,
      'createdAt': now,
      'updatedAt': now,
    });

    batch.update(familyRef, <String, dynamic>{
      'memberIds': FieldValue.arrayUnion(<String>[user.uid]),
      'updatedAt': now,
    });

    batch.set(memberRef, <String, dynamic>{
      'uid': user.uid,
      'name': cleanName,
      'email': cleanEmail,
      'role': 'member',
      'joinedAt': now,
    });

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> saveUserProfileSetup({
    required UserProfile currentProfile,
    required String deviceName,
    required String photoBase64,
    required IncomeFrequency incomeFrequency,
    required int incomeCents,
    String? updatedName,
    String whatsappPhone = '',
    int workDaysPerPeriod = 0,
    int paydayOfWeek = 0,
    int paydayOfMonth = 0,
  }) async {
    final cleanDeviceName = deviceName.trim();
    if (cleanDeviceName.isEmpty || cleanDeviceName.length > 100) {
      throw const AuthFamilyException(
        'Informe um nome para este dispositivo (até 100 caracteres).',
      );
    }
    if (incomeCents <= 0) {
      throw const AuthFamilyException(
        'Informe o valor da sua renda mensal ou semanal.',
      );
    }
    if (photoBase64.length > 250000) {
      throw const AuthFamilyException(
        'A imagem selecionada é muito grande. Tente escolher outra foto.',
      );
    }

    final cleanName = updatedName != null && updatedName.trim().isNotEmpty
        ? _validateName(updatedName)
        : currentProfile.name;

    final platformKey = detectPlatformKey();
    final isNewDevice = currentProfile.deviceId.trim().isEmpty;
    final resolvedDeviceId =
        isNewDevice ? _generateDeviceId(platformKey) : currentProfile.deviceId;

    final userRef = _usersRef.doc(currentProfile.uid);
    final deviceRef = userRef.collection('devices').doc(resolvedDeviceId);
    final memberRef = _familiesRef
        .doc(currentProfile.familyId)
        .collection('members')
        .doc(currentProfile.uid);
    final now = FieldValue.serverTimestamp();

    bool deviceExists = false;
    if (!isNewDevice) {
      try {
        final snap = await deviceRef.get();
        deviceExists = snap.exists;
      } catch (_) {
        deviceExists = false;
      }
    }

    final batch = _db.batch();

    final cleanWhatsapp =
        whatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final cleanWorkDays = workDaysPerPeriod.clamp(0, 31);
    final cleanPaydayWeek = paydayOfWeek.clamp(0, 7);
    final cleanPaydayMonth = paydayOfMonth.clamp(0, 31);
    batch.update(userRef, <String, dynamic>{
      'name': cleanName,
      'profileCompleted': true,
      'photoBase64': photoBase64,
      'deviceId': resolvedDeviceId,
      'deviceName': cleanDeviceName,
      'whatsappPhone': cleanWhatsapp,
      'incomeFrequency': incomeFrequency.key,
      'incomeCents': incomeCents,
      'workDaysPerPeriod': cleanWorkDays,
      'paydayOfWeek': cleanPaydayWeek,
      'paydayOfMonth': cleanPaydayMonth,
      'updatedAt': now,
    });

    if (deviceExists) {
      batch.update(deviceRef, <String, dynamic>{
        'deviceName': cleanDeviceName,
        'platform': platformKey,
        'updatedAt': now,
      });
    } else {
      batch.set(deviceRef, <String, dynamic>{
        'deviceId': resolvedDeviceId,
        'uid': currentProfile.uid,
        'familyId': currentProfile.familyId,
        'deviceName': cleanDeviceName,
        'platform': platformKey,
        'fcmToken': '',
        'notificationsEnabled': true,
        'createdAt': now,
        'updatedAt': now,
      });
    }

    batch.update(memberRef, <String, dynamic>{
      'name': cleanName,
      'photoBase64': photoBase64,
      'deviceName': cleanDeviceName,
      'whatsappPhone': cleanWhatsapp,
      'incomeFrequency': incomeFrequency.key,
      'incomeCents': incomeCents,
      'workDaysPerPeriod': cleanWorkDays,
      'paydayOfWeek': cleanPaydayWeek,
      'paydayOfMonth': cleanPaydayMonth,
      'updatedAt': now,
    });

    try {
      await batch.commit();
      if (cleanName != currentProfile.name) {
        await _auth.currentUser?.updateDisplayName(cleanName);
      }
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> toggleMissedWorkDate({
    required UserProfile currentProfile,
    required DateTime date,
  }) async {
    final key = UserProfile.dateKey(date);
    final updated = List<String>.from(currentProfile.missedWorkDates);
    if (updated.contains(key)) {
      updated.remove(key);
    } else {
      updated.add(key);
      updated.sort();
      if (updated.length > 120) {
        updated.removeRange(0, updated.length - 120);
      }
    }

    final now = FieldValue.serverTimestamp();
    final userRef = _usersRef.doc(currentProfile.uid);
    final memberRef = _familiesRef
        .doc(currentProfile.familyId)
        .collection('members')
        .doc(currentProfile.uid);

    final batch = _db.batch();
    batch.update(userRef, <String, dynamic>{
      'missedWorkDates': updated,
      'updatedAt': now,
    });
    batch.update(memberRef, <String, dynamic>{
      'missedWorkDates': updated,
      'updatedAt': now,
    });
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> markTutorialCompleted({required String uid}) async {
    try {
      await _usersRef.doc(uid).update(<String, dynamic>{
        'tutorialCompleted': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> saveFamilyFinancialSetup({
    required String familyId,
    required int emergencyReserveMonthlyCents,
    required int groceryBudgetMonthlyCents,
    required int minWeeklyFreeCents,
  }) async {
    if (emergencyReserveMonthlyCents < 0 ||
        groceryBudgetMonthlyCents < 0 ||
        minWeeklyFreeCents < 0) {
      throw const AuthFamilyException('Os valores não podem ser negativos.');
    }

    try {
      await _familiesRef.doc(familyId).update(<String, dynamic>{
        'setupCompleted': true,
        'emergencyReserveMonthlyCents': emergencyReserveMonthlyCents,
        'groceryBudgetMonthlyCents': groceryBudgetMonthlyCents,
        'minWeeklyFreeCents': minWeeklyFreeCents,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> updateFamilyName({
    required String familyId,
    required String inviteCode,
    required String newName,
  }) async {
    final cleanName = newName.trim();
    if (cleanName.isEmpty || cleanName.length > 100) {
      throw const AuthFamilyException(
        'O nome da família deve ter entre 1 e 100 caracteres.',
      );
    }

    final batch = _db.batch();
    batch.update(_familiesRef.doc(familyId), <String, dynamic>{
      'name': cleanName,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(_invitesRef.doc(inviteCode), <String, dynamic>{
      'familyName': cleanName,
    });

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> updateFamilySplit({
    required String familyId,
    required String splitMode,
    required Map<String, int> memberSplitPercents,
  }) async {
    try {
      await _familiesRef.doc(familyId).update(<String, dynamic>{
        'splitMode': splitMode,
        'memberSplitPercents': memberSplitPercents,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> updateNextMonthReservePercent({
    required String familyId,
    required int percent,
  }) async {
    try {
      await _familiesRef.doc(familyId).update(<String, dynamic>{
        'nextMonthReservePercent': percent.clamp(0, 100),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translateFirestoreError(e));
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
  }

  static String detectPlatformKey() {
    if (kIsWeb) {
      return 'web';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      default:
        return 'web';
    }
  }

  static String suggestedDeviceLabel() {
    if (kIsWeb) {
      return 'Navegador Web';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Celular Android';
      case TargetPlatform.iOS:
        return 'iPhone';
      case TargetPlatform.windows:
        return 'Computador Windows';
      case TargetPlatform.macOS:
        return 'Mac';
      case TargetPlatform.linux:
        return 'Computador Linux';
      default:
        return 'Meu Dispositivo';
    }
  }

  static String _generateDeviceId(String platformKey) {
    final random = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final suffix = List<String>.generate(
      12,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
    return '${platformKey}_$suffix';
  }

  static String normalizeInviteCode(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  Future<String> _generateUniqueInviteCode() async {
    final random = Random.secure();
    for (var attempt = 0; attempt < 6; attempt++) {
      final buffer = StringBuffer();
      for (var i = 0; i < _inviteCodeLength; i++) {
        buffer.write(_codeAlphabet[random.nextInt(_codeAlphabet.length)]);
      }
      final candidate = buffer.toString();
      final existing = await _invitesRef.doc(candidate).get();
      if (!existing.exists) {
        return candidate;
      }
    }
    throw const AuthFamilyException(
      'Não foi possível gerar um código único para a família. Tente novamente.',
    );
  }

  Future<void> _rollbackCreatedUser(User? createdUser) async {
    if (createdUser == null) {
      return;
    }
    try {
      await createdUser.delete();
    } catch (_) {
      try {
        await _auth.signOut();
      } catch (_) {}
    }
  }

  static String _validateName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const AuthFamilyException('Informe seu nome.');
    }
    if (trimmed.length > 100) {
      throw const AuthFamilyException(
        'O nome pode ter no máximo 100 caracteres.',
      );
    }
    return trimmed;
  }

  static String _validateEmail(String raw) {
    final trimmed = raw.trim().toLowerCase();
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (trimmed.isEmpty || !emailRegex.hasMatch(trimmed)) {
      throw const AuthFamilyException('Informe um endereço de e-mail válido.');
    }
    return trimmed;
  }

  static String _resolveFamilyName(String? rawFamilyName, String userName) {
    final trimmed = rawFamilyName?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return trimmed.length > 100 ? trimmed.substring(0, 100) : trimmed;
    }
    final firstName = userName.split(RegExp(r'\s+')).first;
    final generated = 'Família de $firstName';
    return generated.length > 100 ? generated.substring(0, 100) : generated;
  }

  static String _translateAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Este e-mail já está em uso. Tente entrar na sua conta.';
      case 'invalid-email':
        return 'O formato do e-mail informado é inválido.';
      case 'weak-password':
        return 'Escolha uma senha mais forte (mínimo de 6 caracteres).';
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'E-mail ou senha incorretos.';
      case 'user-disabled':
        return 'Esta conta foi desativada.';
      case 'too-many-requests':
        return 'Muitas tentativas seguidas. Aguarde alguns instantes e tente novamente.';
      case 'network-request-failed':
        return 'Sem conexão com a internet. Verifique sua rede.';
      default:
        return 'Erro de autenticação (${e.code}). Tente novamente.';
    }
  }

  static String _translateFirestoreError(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'Permissão negada ao salvar os dados. Verifique sua sessão.';
      case 'unavailable':
        return 'Serviço temporariamente indisponível. Verifique sua conexão.';
      default:
        return 'Erro ao salvar os dados (${e.code}). Tente novamente.';
    }
  }
}
