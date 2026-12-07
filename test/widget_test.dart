import 'package:flutter_test/flutter_test.dart';
import 'package:gyarb_1frontend/app_model.dart';

void main() {
  test('API errors preserve a human-readable message', () {
    const error = ApiException('Kunde inte nå backend.');
    expect(error.toString(), 'Kunde inte nå backend.');
  });
}
