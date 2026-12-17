import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';

void main() {
  test('Ortsnamen ohne Rechtsform und Klammern', () {
    expect(niceSpotName('Vits Kaffee GmbH & Co.KG'), 'Vits Kaffee');
    expect(niceSpotName('Munich Monks Rugby Club (MMRC)'), 'Munich Monks Rugby Club');
    expect(niceSpotName('Café la Maison'), 'Café la Maison');
    expect(niceSpotName('AG'), 'AG');
  });

  test('Stadt-Anhängsel weg', () {
    expect(niceSpotName('Yaras Café & Deli / München'), 'Yaras Café & Deli');
    expect(niceSpotName('Bar Centrale, Munich'), 'Bar Centrale');
    expect(niceSpotName('Café Kosmos, München-Schwabing'), 'Café Kosmos');
    expect(niceSpotName('Biergarten, Münchener Freiheit'), 'Biergarten, Münchener Freiheit');
    expect(niceSpotName('Munich Monks Rugby Club'), 'Munich Monks Rugby Club');
  });
}
