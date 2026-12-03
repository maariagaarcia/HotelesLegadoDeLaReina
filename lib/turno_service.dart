
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flutter/foundation.dart';


class TurnoFirebase {
  final String id;
  final String empleadoId;
  final String hotelId;
  final String departamento;
  final DateTime fecha;
  final int horaInicio;
  final int horaFin;
  final bool activo;

  const TurnoFirebase({
    required this.id,
    required this.empleadoId,
    required this.hotelId,
    required this.departamento,
    required this.fecha,
    required this.horaInicio,
    required this.horaFin,
    required this.activo,
  });
}

class TurnoService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<TurnoFirebase>> obtenerTurnos() {
    return _db
        .collection('turnos')
        .where('activo', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final datos = doc.data();

        return TurnoFirebase(
          id: doc.id,
          empleadoId: datos['empleadoId'] as String? ?? '',
          hotelId: datos['hotelId'] as String? ?? '',
          departamento:
              datos['departamento'] as String? ?? '',
          fecha: DateTime.parse(datos['fecha'] as String),
          horaInicio:
              (datos['horaInicio'] as num).toInt(),
          horaFin:
              (datos['horaFin'] as num).toInt(),
          activo: datos['activo'] as bool? ?? false,
        );
      }).toList();
    });
  }

Future<bool> existeSolapamiento({
  required String empleadoId,
  required DateTime fecha,
  required int horaInicio,
  required int horaFin,
}) async {
  final fechaTexto =
      '${fecha.year.toString().padLeft(4, '0')}-'
      '${fecha.month.toString().padLeft(2, '0')}-'
      '${fecha.day.toString().padLeft(2, '0')}';

  final consulta = await _db
      .collection('turnos')
      .where('empleadoId', isEqualTo: empleadoId)
      .where('activo', isEqualTo: true)
      .get();

  for (final documento in consulta.docs) {
    final datos = documento.data();

    if (datos['fecha'] != fechaTexto) continue;

    final inicio = (datos['horaInicio'] as num).toInt();
    final fin = (datos['horaFin'] as num).toInt();

    if (horaInicio < fin && horaFin > inicio) {
      return true;
    }
  }

  return false;
}

Future<bool> cumpleDescanso12Horas({
  required String empleadoId,
  required DateTime fecha,
  required int horaInicio,
  required int horaFin,
}) async {
  final consulta = await _db
      .collection('turnos')
      .where('empleadoId', isEqualTo: empleadoId)
      .where('activo', isEqualTo: true)
      .get();

  final dia = DateTime(
    fecha.year,
    fecha.month,
    fecha.day,
  );

  final nuevoInicio = dia.add(
    Duration(hours: horaInicio),
  );

  final nuevoFin = dia.add(
    Duration(hours: horaFin),
  );

  for (final documento in consulta.docs) {
    final datos = documento.data();

    final fechaAnterior =
        DateTime.parse(datos['fecha'] as String);

    final inicioAnterior = fechaAnterior.add(
      Duration(
        hours: (datos['horaInicio'] as num).toInt(),
      ),
    );

    final finAnterior = fechaAnterior.add(
      Duration(
        hours: (datos['horaFin'] as num).toInt(),
      ),
    );

    Duration? descanso;

    if (!nuevoInicio.isBefore(finAnterior)) {
      descanso = nuevoInicio.difference(finAnterior);
    } else if (!inicioAnterior.isBefore(nuevoFin)) {
      descanso = inicioAnterior.difference(nuevoFin);
    } else {
      // Los turnos se solapan.
      return false;
    }

    if (descanso < const Duration(hours: 12)) {
      return false;
    }
  }

  return true;
}

Future<bool> superaHorasSemanales({
  required String empleadoId,
  required DateTime fecha,
  required int horaInicio,
  required int horaFin,
  required int horasContratadas,
}) async {
  // Obtener los turnos activos del empleado.
  final consulta = await _db
      .collection('turnos')
      .where('empleadoId', isEqualTo: empleadoId)
      .where('activo', isEqualTo: true)
      .get();

  // Calcular el lunes y el domingo de esa semana.
  final dia = DateTime(fecha.year, fecha.month, fecha.day);

  final lunes = dia.subtract(
    Duration(days: dia.weekday - DateTime.monday),
  );

  final lunesSiguiente = lunes.add(
    const Duration(days: 7),
  );

  int horasAcumuladas = 0;

  for (final documento in consulta.docs) {
    final datos = documento.data();

    final fechaTurno =
        DateTime.parse(datos['fecha'] as String);

    if (!fechaTurno.isBefore(lunes) &&
        fechaTurno.isBefore(lunesSiguiente)) {
      final inicio = (datos['horaInicio'] as num).toInt();
      final fin = (datos['horaFin'] as num).toInt();

      horasAcumuladas += fin - inicio;
    }
  }

  // Añadir las horas del turno que queremos crear.
  horasAcumuladas += horaFin - horaInicio;

  return horasAcumuladas > horasContratadas;
}

Future<String> validarTurnoFirebase({
  required String empleadoId,
  required DateTime fecha,
  required int horaInicio,
  required int horaFin,
  required int horasContratadas,
}) async {

  // Comprobar que el horario es válido.
  if (horaInicio < 0 ||
      horaFin > 24 ||
      horaInicio >= horaFin) {
    return 'BLOQUEADA: horario incorrecto.';
  }

  // RN01: comprobar solapamientos.
  final solapamiento = await existeSolapamiento(
    empleadoId: empleadoId,
    fecha: fecha,
    horaInicio: horaInicio,
    horaFin: horaFin,
  );

  if (solapamiento) {
    return 'BLOQUEADA: solapamiento con otro turno (RN01).';
  }

  // RN02: descanso mínimo de 12 horas.
  final descansoValido = await cumpleDescanso12Horas(
    empleadoId: empleadoId,
    fecha: fecha,
    horaInicio: horaInicio,
    horaFin: horaFin,
  );

  if (!descansoValido) {
    return 'BLOQUEADA: descanso inferior a 12 horas (RN02).';
  }

  // RN03: jornada semanal.
  final superaHoras = await superaHorasSemanales(
    empleadoId: empleadoId,
    fecha: fecha,
    horaInicio: horaInicio,
    horaFin: horaFin,
    horasContratadas: horasContratadas,
  );

  if (superaHoras) {
    return 'ADVERTENCIA: se supera la jornada semanal (RN03).';
  }

  return 'VALIDA: turno compatible con las reglas comprobadas.';
}

Future<bool> existeTurnoExacto({
  required String empleadoId,
  required DateTime fecha,
  required int horaInicio,
  required int horaFin,
}) async {
  final fechaTexto =
      '${fecha.year.toString().padLeft(4, '0')}-'
      '${fecha.month.toString().padLeft(2, '0')}-'
      '${fecha.day.toString().padLeft(2, '0')}';

  final consulta = await _db
      .collection('turnos')
      .where('empleadoId', isEqualTo: empleadoId)
      .where('activo', isEqualTo: true)
      .get();

  for (final documento in consulta.docs) {
    final datos = documento.data();

    if (datos['fecha'] == fechaTexto &&
        datos['horaInicio'] == horaInicio &&
        datos['horaFin'] == horaFin) {
      return true;
    }
  }

  return false;
}


Future<String> crearTurno({
  required String empleadoId,
  required String hotelId,
  required String departamento,
  required DateTime fecha,
  required int horaInicio,
  required int horaFin,
}) async {
  final fechaTexto =
      '${fecha.year.toString().padLeft(4, '0')}-'
      '${fecha.month.toString().padLeft(2, '0')}-'
      '${fecha.day.toString().padLeft(2, '0')}';

  // Evitar identificadores diferentes para un mismo turno.
  final turnoId =
      'turno_${empleadoId}_${fechaTexto}_${horaInicio}_$horaFin';

  final referencia = _db.collection('turnos').doc(turnoId);

  // Comprobar si ya existe.
  final existente = await referencia.get(
    const GetOptions(source: Source.server),
  );

  if (existente.exists) {
    throw StateError(
      'Este turno ya existe en Firebase.',
    );
  }

  // Los permisos publicados permiten crear,
  // pero no modificar un documento existente.
  await referencia.set({
    'empleadoId': empleadoId,
    'hotelId': hotelId,
    'departamento': departamento,
    'fecha': fechaTexto,
    'horaInicio': horaInicio,
    'horaFin': horaFin,
    'activo': true,
  });

  debugPrint('Turno guardado en Firebase: $turnoId');

  return turnoId;
}


Future<String> validarCesionTurno({
  required String turnoId,
  required String empleadoOrigenId,
  required String empleadoDestinoId,
}) async {
  try {
    // 1. Comprobar que son empleados diferentes.
    if (empleadoOrigenId == empleadoDestinoId) {
      return 'BLOQUEADA: no puedes cederte un turno a ti mismo.';
    }

    // 2. Recuperar el turno original.
    final documentoTurno = await _db
        .collection('turnos')
        .doc(turnoId)
        .get(const GetOptions(source: Source.server));

    if (!documentoTurno.exists) {
      return 'BLOQUEADA: el turno no existe.';
    }

    final turno = documentoTurno.data()!;

    if (turno['activo'] != true ||
        turno['empleadoId'] != empleadoOrigenId) {
      return 'BLOQUEADA: el turno no pertenece al solicitante.';
    }

    // 3. Recuperar al empleado que cubriría el turno.
    final documentoDestino = await _db
        .collection('empleados')
        .doc(empleadoDestinoId)
        .get(const GetOptions(source: Source.server));

    if (!documentoDestino.exists) {
      return 'BLOQUEADA: el empleado propuesto no existe.';
    }

    final destino = documentoDestino.data()!;

    if (destino['activo'] != true) {
      return 'BLOQUEADA: el empleado propuesto está inactivo.';
    }

    // 4. Comprobar el hotel y el departamento.
    if (destino['hotelId'] != turno['hotelId']) {
      return 'BLOQUEADA: los empleados pertenecen '
          'a hoteles diferentes.';
    }

    if (destino['departamento'] != turno['departamento']) {
      return 'BLOQUEADA: el departamento no coincide.';
    }

    // 5. Recuperar fecha y horario.
    final fecha = DateTime.parse(turno['fecha'] as String);
    final inicio = (turno['horaInicio'] as num).toInt();
    final fin = (turno['horaFin'] as num).toInt();

    final horasContratadas =
        (destino['horasSemanales'] as num).toInt();

    // 6. Reutilizar las validaciones existentes.
    final resultado = await validarTurnoFirebase(
      empleadoId: empleadoDestinoId,
      fecha: fecha,
      horaInicio: inicio,
      horaFin: fin,
      horasContratadas: horasContratadas,
    );

    return resultado;
  } catch (e) {
    debugPrint('Error validando cesión de turno: $e');

    return 'ERROR: no se pudo completar la validación.';
  }
}

Future<String> aprobarCesionTurno({
  required String solicitudId,
}) async {
  try {
    final solicitudRef = _db
        .collection('solicitudesIntercambio')
        .doc(solicitudId);

    // Recuperar la solicitud actual.
    final solicitudDoc = await solicitudRef.get(
      const GetOptions(source: Source.server),
    );

    if (!solicitudDoc.exists) {
      return 'ERROR: la solicitud no existe.';
    }

    final solicitud = solicitudDoc.data()!;

    if (solicitud['estado'] != 'pendiente') {
      return 'BLOQUEADA: la solicitud ya fue gestionada.';
    }

    final turnoId = solicitud['turnoId'] as String;
    final origenId = solicitud['empleadoId'] as String;
    final destinoId = solicitud['destinatarioId'] as String;

    // Comprobar las reglas antes de aprobar.
    final validacion = await validarCesionTurno(
      turnoId: turnoId,
      empleadoOrigenId: origenId,
      empleadoDestinoId: destinoId,
    );

    // Solo se permite aprobar una validación correcta.
    if (!validacion.startsWith('VALIDA')) {
      return validacion;
    }

    final turnoRef = _db.collection('turnos').doc(turnoId);
    final destinoRef = _db.collection('empleados').doc(destinoId);

    // Cambiar el turno y aprobar la solicitud conjuntamente.
    
await _db.runTransaction((transaction) async {
  debugPrint('PASO A: leyendo solicitud');

  final solicitudActual =
      await transaction.get(solicitudRef);

  debugPrint('PASO B: solicitud leída, leyendo turno');

  final turnoActual =
      await transaction.get(turnoRef);

  debugPrint('PASO C: turno leído, leyendo empleado');

  final destinoActual =
      await transaction.get(destinoRef);

  debugPrint('PASO D: empleado leído, comprobando datos');


      if (!solicitudActual.exists ||
          solicitudActual.data()?['estado'] != 'pendiente') {
        throw StateError(
          'La solicitud ya no está pendiente.',
        );
      }

      final datosSolicitud = solicitudActual.data()!;

      if (datosSolicitud['turnoId'] != turnoId ||
          datosSolicitud['empleadoId'] != origenId ||
          datosSolicitud['destinatarioId'] != destinoId) {
        throw StateError(
          'La solicitud ha cambiado.',
        );
      }

      if (!turnoActual.exists ||
          turnoActual.data()?['activo'] != true ||
          turnoActual.data()?['empleadoId'] != origenId) {
        throw StateError(
          'El turno ya no pertenece al solicitante.',
        );
      }

      if (!destinoActual.exists ||
          destinoActual.data()?['activo'] != true ||
          destinoActual.data()?['hotelId'] !=
              turnoActual.data()?['hotelId'] ||
          destinoActual.data()?['departamento'] !=
              turnoActual.data()?['departamento']) {
        throw StateError(
          'El empleado de destino ya no es compatible.',
        );
      }

      transaction.update(turnoRef, {
  'empleadoId': destinoId,
  'ultimaCesionId': solicitudId,
});

      transaction.update(solicitudRef, {
        'estado': 'aprobada',
      });
    });

    return 'APROBADA: el turno se ha asignado al compañero.';
  } catch (e) {
    debugPrint('Error aprobando cesión: $e');

    return 'ERROR: no se pudo aprobar la cesión: $e';
  }
}

}
