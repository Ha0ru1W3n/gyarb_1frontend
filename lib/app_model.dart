import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class Api {
  Api(this.url);
  String url;

  Uri _uri(String path) =>
      Uri.parse('${url.replaceFirst(RegExp(r'/$'), '')}$path');
  Future<dynamic> get(String path) => _send(http.get(_uri(path)));
  Future<dynamic> post(String path) => _send(http.post(_uri(path)));
  Future<dynamic> _send(Future<http.Response> request) async {
    try {
      final response = await request.timeout(const Duration(seconds: 60));
      final data = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          data is Map
              ? '${data['error'] ?? 'HTTP-fel'}'
              : 'HTTP-fel ${response.statusCode}',
        );
      }
      return data;
    } on SocketException {
      throw ApiException('Kunde inte nå backend på $url.');
    } on TimeoutException {
      throw const ApiException('Anropet tog för lång tid.');
    } on FormatException {
      throw const ApiException('Backend returnerade ett ogiltigt svar.');
    }
  }
}

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AppModel extends ChangeNotifier {
  AppModel() : api = Api('http://localhost:8080');
  final Api api;
  bool connected = false;
  bool apiKeyConfigured = false;
  bool sending = false;
  String? error;
  Map<String, dynamic>? study;
  Timer? studyTimer;

  Future<void> initialise() async {
    await checkConnection();
    if (!connected) return;
    try {
      final latest = Map<String, dynamic>.from(
        await api.get('/v1/studies/latest'),
      );
      if (latest['id'] is String) await loadStudy(state: latest);
    } catch (_) {
      // Connection state already reports the actionable error.
    }
  }

  Future<void> loadStudy({required Map<String, dynamic> state}) async {
    study = state;
    notifyListeners();
  }

  Future<void> checkConnection() async {
    try {
      final health = Map<String, dynamic>.from(await api.get('/health'));
      apiKeyConfigured = health['api_key_configured'] == true;
      connected = true;
      error = null;
    } catch (exception) {
      connected = false;
      apiKeyConfigured = false;
      error = '$exception';
    }
    notifyListeners();
  }

  Future<bool> startBenchmark() async {
    sending = true;
    error = null;
    notifyListeners();
    try {
      study = Map<String, dynamic>.from(await api.post('/v1/studies'));
      _pollStudy();
      return true;
    } catch (exception) {
      error = '$exception';
      return false;
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  void _pollStudy() {
    studyTimer?.cancel();
    studyTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        study = Map<String, dynamic>.from(await api.get('/v1/studies/active'));
        if (const ['completed', 'failed'].contains(study!['status'])) {
          timer.cancel();
          await loadStudy(state: study!);
        }
        notifyListeners();
      } catch (exception) {
        error = '$exception';
        timer.cancel();
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    studyTimer?.cancel();
    super.dispose();
  }
}
