import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

class AiPlanOption {
  const AiPlanOption({
    required this.id,
    required this.title,
    required this.badge,
    required this.description,
    required this.estimatedWeeklyFreeText,
    required this.emergencyReserveMonthlyCents,
    required this.groceryBudgetMonthlyCents,
    required this.minWeeklyFreeCents,
    required this.spreadEvenly,
    required this.billMaxWeeks,
    required this.summary,
  });

  final String id;
  final String title;
  final String badge;
  final String description;
  final String estimatedWeeklyFreeText;
  final int emergencyReserveMonthlyCents;
  final int groceryBudgetMonthlyCents;
  final int minWeeklyFreeCents;
  final bool spreadEvenly;
  final Map<String, int> billMaxWeeks;
  final String summary;

  factory AiPlanOption.fromJson(Map<String, dynamic> json) {
    final rawBillMax = json['billMaxWeeks'];
    final parsedMax = <String, int>{};
    if (rawBillMax is Map) {
      for (final e in rawBillMax.entries) {
        final k = e.key.toString().trim().toLowerCase();
        final v = e.value;
        if (k.isNotEmpty && v is num && v >= 1 && v <= 5) {
          parsedMax[k] = v.toInt();
        }
      }
    }
    return AiPlanOption(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Opção',
      badge: (json['badge'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      estimatedWeeklyFreeText:
          (json['estimatedWeeklyFreeText'] as String?) ?? '',
      emergencyReserveMonthlyCents:
          (json['emergencyReserveMonthlyCents'] as num?)?.toInt() ?? 0,
      groceryBudgetMonthlyCents:
          (json['groceryBudgetMonthlyCents'] as num?)?.toInt() ?? 0,
      minWeeklyFreeCents: (json['minWeeklyFreeCents'] as num?)?.toInt() ?? 0,
      spreadEvenly: json['spreadEvenly'] as bool? ?? true,
      billMaxWeeks: parsedMax,
      summary: (json['summary'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'badge': badge,
    'description': description,
    'estimatedWeeklyFreeText': estimatedWeeklyFreeText,
    'emergencyReserveMonthlyCents': emergencyReserveMonthlyCents,
    'groceryBudgetMonthlyCents': groceryBudgetMonthlyCents,
    'minWeeklyFreeCents': minWeeklyFreeCents,
    'spreadEvenly': spreadEvenly,
    'billMaxWeeks': billMaxWeeks,
    'summary': summary,
  };
}

class AiPlanService {
  AiPlanService._();
  static final AiPlanService instance = AiPlanService._();

  static const String _baseUrl = 'https://whatsapp-bot-omega-ten.vercel.app';

  Future<void> _authorize(HttpClientRequest request) async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null || token.isEmpty) {
      throw Exception('Entre na sua conta para usar o planejamento com IA.');
    }
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
  }

  Future<List<AiPlanOption>> fetchThreePlans({
    required String familyId,
    required String uid,
    required String monthKey,
    required String monthLabel,
    required int availableWeeks,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25);
    try {
      final req = await client.postUrl(
        Uri.parse('$_baseUrl/api/suggest_plans'),
      );
      await _authorize(req);
      req.headers.contentType = ContentType.json;
      req.add(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'familyId': familyId,
            'uid': uid,
            'monthKey': monthKey,
            'monthLabel': monthLabel,
            'availableWeeks': availableWeeks,
          }),
        ),
      );
      final res = await req.close().timeout(const Duration(seconds: 35));
      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (res.statusCode != 200 || decoded is! Map<String, dynamic>) {
        final msg = decoded is Map ? decoded['error'] : body;
        throw Exception(
          msg ?? 'Erro ao consultar Miúdo IA (${res.statusCode})',
        );
      }
      final rawPlans = decoded['plans'];
      if (rawPlans is! List) {
        throw Exception('Resposta inválida da IA.');
      }
      return rawPlans
          .whereType<Map>()
          .map((e) => AiPlanOption.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> applyPlan({
    required String familyId,
    required String uid,
    required String monthKey,
    required String monthLabel,
    required bool isCurrentMonth,
    required AiPlanOption plan,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.postUrl(Uri.parse('$_baseUrl/api/apply_plan'));
      await _authorize(req);
      req.headers.contentType = ContentType.json;
      req.add(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'familyId': familyId,
            'uid': uid,
            'monthKey': monthKey,
            'monthLabel': monthLabel,
            'isCurrentMonth': isCurrentMonth,
            'plan': plan.toJson(),
          }),
        ),
      );
      final res = await req.close().timeout(const Duration(seconds: 25));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) {
        String msg = 'Erro ao aplicar plano (${res.statusCode})';
        try {
          final decoded = jsonDecode(body);
          if (decoded is Map && decoded['error'] != null) {
            msg = decoded['error'].toString();
          }
        } catch (_) {}
        throw Exception(msg);
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> removePlanOverride({
    required String familyId,
    required String uid,
    required String monthKey,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.postUrl(Uri.parse('$_baseUrl/api/apply_plan'));
      await _authorize(req);
      req.headers.contentType = ContentType.json;
      req.add(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'familyId': familyId,
            'uid': uid,
            'monthKey': monthKey,
            'remove': true,
          }),
        ),
      );
      final res = await req.close().timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) {
        throw Exception('Erro ao remover ajuste (${res.statusCode})');
      }
    } finally {
      client.close(force: true);
    }
  }
}
