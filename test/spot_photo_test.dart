import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';

/// Belal 15.12.: eigene Ortsfotos von Wikimedia Commons, Nachweis hinten.
void main() {
  test('Ort ohne eigenes Foto', () {
    expect(SpotPhoto.fromJson({'photo_url': null}), isNull);
    expect(SpotPhoto.fromJson({}), isNull);
  });

  test('Nachweis nennt Urheber, Lizenz und Quelle', () {
    final p = SpotPhoto.fromJson({
      'photo_url': 'https://example.org/Q1.jpg',
      'photo_credit': 'Max Muster',
      'photo_license': 'CC BY-SA 4.0',
      'photo_page': 'https://commons.wikimedia.org/wiki/File:X.jpg',
    })!;
    expect(p.line, 'Foto: Max Muster, CC BY-SA 4.0, Wikimedia Commons');
  });

  test('Gemeinfreies Foto ohne Urheber', () {
    const p = SpotPhoto(url: 'https://example.org/Q2.jpg', license: 'Public domain');
    expect(p.line, 'Foto: Wikimedia Commons, Public domain');
  });
}
