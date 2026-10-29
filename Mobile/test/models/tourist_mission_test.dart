import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/services/mission_location_verifier.dart';

void main() {
  test('demostraciones explícitas, identificadores estables y únicos', () {
    expect(demoTouristMissions.map((mission) => mission.id), [
      'demo-mission-01',
      'demo-mission-02',
    ]);
    expect(demoTouristMissions.every((mission) => mission.isDemo), isTrue);
    expect(
      demoTouristMissions.map((mission) => mission.id).toSet().length,
      demoTouristMissions.length,
    );
    expect(() => demoTouristMissions.clear(), throwsUnsupportedError);
  });

  test('respuesta local ignora solo mayúsculas y espacios exteriores', () {
    final riddle = MissionRiddle(
      question: '  Pregunta de demostración  ',
      expectedAnswer: '  Mapa  ',
    );
    expect(riddle.question, 'Pregunta de demostración');
    expect(riddle.accepts(' MAPA '), isTrue);
    expect(riddle.accepts(''), isFalse);
    expect(riddle.accepts('mapas'), isFalse);
    expect(riddle.accepts('ma pa'), isFalse);
  });

  test('no elimina acentos ni acepta coincidencias parciales', () {
    final riddle = MissionRiddle(
      question: 'Ejemplo',
      expectedAnswer: 'orientación',
    );
    expect(riddle.accepts('ORIENTACIÓN'), isTrue);
    expect(riddle.accepts('orientacion'), isFalse);
    expect(riddle.accepts('la orientación'), isFalse);
  });

  test('rechaza preguntas y respuestas esperadas vacías', () {
    expect(
      () => MissionRiddle(question: ' ', expectedAnswer: 'mapa'),
      throwsArgumentError,
    );
    expect(
      () => MissionRiddle(question: 'Pregunta', expectedAnswer: ' '),
      throwsArgumentError,
    );
  });

  test('misión exige identificador y textos no vacíos', () {
    TouristMission build({
      String id = 'id',
      String title = 'Título',
      String description = 'Descripción',
    }) => TouristMission(
      id: id,
      title: title,
      description: description,
      isDemo: true,
      riddle: MissionRiddle(question: 'Pregunta', expectedAnswer: 'mapa'),
    );
    expect(() => build(id: ' '), throwsArgumentError);
    expect(() => build(title: ' '), throwsArgumentError);
    expect(() => build(description: ' '), throwsArgumentError);
    expect(build(id: ' id ').id, 'id');
  });

  test('resultado geográfico exige identificador de misión', () {
    expect(
      () => MissionLocationVerification(
        missionId: ' ',
        status: MissionLocationStatus.verified,
      ),
      throwsArgumentError,
    );
    expect(
      MissionLocationVerification(
        missionId: ' demo-mission-01 ',
        status: MissionLocationStatus.rejected,
      ).missionId,
      'demo-mission-01',
    );
  });
}
