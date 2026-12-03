import 'hotel_service.dart';
import 'turno_service.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'foto_perfil_empleado.dart';
import 'intercambios_empleado.dart';
import 'ausencias_empleado.dart';
import 'empleado_service.dart';
import 'invitacion_service.dart';
import 'registro_empleado.dart';
import 'turno_service.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'calendario_empleado.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const LegadoApp());
}

const navy = Color(0xFF233349);
const ink = Color(0xFF29364A);
const muted = Color(0xFF758197);
const cream = Color(0xFFF7F5F1);
const purple = Color(0xFF605A9D);
const peach = Color(0xFFF0C9B8);
const gold = Color(0xFFD5B07A);


class Employee {
  Employee(
    this.id,
    this.name,
    this.department,
    this.weeklyHours,
    this.initials,
    this.hotelId, {
    this.firebaseId,
  });

 final int id;
final String? firebaseId;
String name;
String department;
String initials;
int weeklyHours;
int hotelId;
String? photoBase64;
}



class Shift {
  Shift(
    this.id,
    this.employeeId,
    this.day,
    this.start,
    this.end,
    this.department,
    this.hotelId, {
    this.firebaseId,
  });

  // Identificador local del turno.
  final int id;

  // Identificador del empleado en DemoStore.
  final int employeeId;

  // Hotel al que pertenece el turno.
  final int hotelId;

  // Fecha del turno.
  final DateTime day;

  // Horario del turno.
  final int start;
  final int end;

  // Departamento.
  final String department;

  // Identificador del documento en Firestore.
  String? firebaseId;
}


class Absence {
  Absence(this.employeeId, this.day, this.reason);
  final int employeeId;
  final DateTime day;
  final String reason;
}

class Swap {
  Swap(this.fromId, this.toId, this.shiftId);
  final int fromId, toId, shiftId;
  bool approved = false;
  bool rejected = false;
}

const hotels = <String>['Hotel Legado de la Reina · Centro', 'Hotel Legado de la Reina · Jardines', 'Hotel Legado de la Reina · Mirador'];

class DemoStore extends ChangeNotifier {
  StreamSubscription<List<EmpleadoFirebase>>? empleadosSubscription;

StreamSubscription<List<TurnoFirebase>>? turnosSubscription;


Future<void> probarValidacionFirebase() async {
  try {
    final resultado = await TurnoService().validarTurnoFirebase(
      
empleadoId: 'rafael_perez_diaz',
fecha: DateTime(2026, 12, 3),
horaInicio: 9,
horaFin: 15,
horasContratadas: 10,

    );

    debugPrint('--- PRUEBA DE VALIDACIÓN FIREBASE ---');
    debugPrint('Resultado: $resultado');
  } catch (e) {
    debugPrint('Error en la validación Firebase: $e');
  }
}


Future<void> comprobarPermisosFirebase() async {
  debugPrint('--- DIAGNÓSTICO FIREBASE ---');

  final proyectoAuth =
      FirebaseAuth.instance.app.options.projectId;

  final proyectoFirestore =
      FirebaseFirestore.instance.app.options.projectId;

  debugPrint('Proyecto Authentication: $proyectoAuth');
  debugPrint('Proyecto Firestore: $proyectoFirestore');

  final usuario = FirebaseAuth.instance.currentUser;

  debugPrint('Usuario autenticado: ${usuario != null}');
  debugPrint('Correo verificado: ${usuario?.emailVerified}');

  if (usuario == null) {
    debugPrint('ERROR: No hay sesión activa.');
    return;
  }

  try {
    final token = await usuario.getIdTokenResult(true);

    debugPrint('Token actualizado correctamente');
    debugPrint('Proveedor: ${token.signInProvider}');
  } catch (e) {
    debugPrint('Error actualizando token: $e');
    return;
  }

  final usuarioActual = FirebaseAuth.instance.currentUser;

  debugPrint(
    'Sesión activa: ${usuarioActual != null}',
  );

  debugPrint(
    'Mismo usuario: ${usuarioActual?.uid == usuario.uid}',
  );

  if (usuarioActual == null ||
      usuarioActual.uid != usuario.uid) {
    return;
  }

  try {
    final documento = await FirebaseFirestore.instance
        .collection('usuarios')
        .doc(usuarioActual.uid)
        .get(const GetOptions(source: Source.server));

    debugPrint('Perfil encontrado: ${documento.exists}');
    debugPrint('Rol: ${documento.data()?['rol']}');
    debugPrint('Activo: ${documento.data()?['activo']}');
  } on FirebaseException catch (e) {
    debugPrint('Error leyendo perfil: ${e.code}');
    debugPrint('Detalle: ${e.message}');
  } catch (e) {
    debugPrint('Error inesperado: $e');
  }

  debugPrint('--- FIN DIAGNÓSTICO FIREBASE ---');
}



List<Shift> obtenerTurnosCandidatosMigracion() {
  final candidatos = <Shift>[];

  for (final turno in shifts) {
    // Solo turnos que aún no están vinculados a Firebase.
    if (turno.firebaseId != null &&
        turno.firebaseId!.isNotEmpty) {
      continue;
    }

    final duracion = turno.end - turno.start;

    // Apartar horarios anómalos para revisión manual.
    if (duracion <= 0 ||
        duracion > 12 ||
        turno.start < 0 ||
        turno.end > 24) {
      debugPrint(
        'REVISIÓN MANUAL: turno ${turno.id}',
      );
      continue;
    }

    // Comprobar que conocemos al empleado.
    final empleadosEncontrados = employees.where(
      (e) => e.id == turno.employeeId,
    );

    if (empleadosEncontrados.length != 1) {
      continue;
    }

    final empleado = empleadosEncontrados.first;

    // Comprobar que tiene ID de Firebase
    // y pertenece al hotel del turno.
    if (empleado.firebaseId == null ||
        empleado.firebaseId!.isEmpty ||
        empleado.hotelId != turno.hotelId ||
        obtenerFirebaseIdHotel(turno.hotelId) == null) {
      continue;
    }

    candidatos.add(turno);
  }

  return candidatos;
}
List<Shift> obtenerTurnosListosMigracion() {
  final listos = <Shift>[];

  final candidatos = obtenerTurnosCandidatosMigracion();

  for (final turno in candidatos) {
    final resultado = validate(
      turno.employeeId,
      turno.day,
      turno.start,
      turno.end,
      ignoreShiftId: turno.id,
    );

    if (resultado.state == 'VALIDA') {
      listos.add(turno);
    }
  }

  return listos;
}



void comprobarCandidatosMigracion() {
  debugPrint('--- REVISIÓN DE MIGRACIÓN ---');

  final candidatos = obtenerTurnosCandidatosMigracion();

  int validos = 0;
  int advertencias = 0;
  int bloqueados = 0;

  for (final turno in candidatos) {
    final resultado = validate(
      turno.employeeId,
      turno.day,
      turno.start,
      turno.end,
      ignoreShiftId: turno.id,
    );

    debugPrint(
      'TURNO ${turno.id} | '
      '${employeeName(turno.employeeId)} | '
      '${resultado.state} | '
      '${resultado.message}',
    );

    if (resultado.state == 'VALIDA') {
      validos++;
    } else if (resultado.state == 'ADVERTENCIA') {
      advertencias++;
    } else {
      bloqueados++;
    }
  }

  debugPrint('--- RESULTADOS DE VALIDACIÓN LOCAL ---');
  debugPrint('Turnos válidos: $validos');
  debugPrint('Turnos con advertencias: $advertencias');
  debugPrint('Turnos bloqueados: $bloqueados');
}
void comprobarTurnosListosMigracion() {
  debugPrint('--- TURNOS LISTOS PARA MIGRAR ---');

  final listos = obtenerTurnosListosMigracion();

  for (final turno in listos) {
    debugPrint(
      'LISTO: turno ${turno.id} | '
      'Empleado: ${employeeName(turno.employeeId)} | '
      'Fecha: ${dateLabel(turno.day)} | '
      'Horario: ${hourLabel(turno.start)}–${hourLabel(turno.end)} | '
      'Hotel: ${obtenerFirebaseIdHotel(turno.hotelId) ?? "DESCONOCIDO"}',
    );
  }

  debugPrint('Total listos para migración segura: ${listos.length}');
}

Future<void> comprobarDuplicadosFirebase() async {
  debugPrint('--- COMPROBACIÓN DE DUPLICADOS FIREBASE ---');

  final turnos = obtenerTurnosListosMigracion();
  final servicio = TurnoService();

  int sinDuplicados = 0;
  int duplicados = 0;
  int errores = 0;

  for (final turno in turnos) {
    final empleadoId = obtenerFirebaseIdEmpleado(
      turno.employeeId,
    );

    if (empleadoId == null) {
      debugPrint(
        'REVISAR: turno ${turno.id} sin empleado Firebase',
      );
      errores++;
      continue;
    }

    try {
      final existe = await servicio.existeTurnoExacto(
        empleadoId: empleadoId,
        fecha: turno.day,
        horaInicio: turno.start,
        horaFin: turno.end,
      );

      if (existe) {
        duplicados++;
        debugPrint(
          'DUPLICADO: turno ${turno.id} ya existe en Firebase',
        );
      } else {
        sinDuplicados++;
        debugPrint(
          'SIN DUPLICADO EXACTO: turno ${turno.id}',
        );
      }
    } catch (e) {
      errores++;
      debugPrint(
        'ERROR comprobando turno ${turno.id}: $e',
      );
    }
  }

  debugPrint('--- RESULTADOS DE DUPLICADOS ---');
  debugPrint('Sin duplicado exacto: $sinDuplicados');
  debugPrint('Duplicados encontrados: $duplicados');
  debugPrint('Errores de comprobación: $errores');
}

Future<void> comprobarConflictosMigracionFirebase() async {
  debugPrint('--- CONFLICTOS DE MIGRACIÓN FIREBASE ---');

  final servicio = TurnoService();
  final candidatos = obtenerTurnosListosMigracion();

  int compatibles = 0;
  int advertencias = 0;
  int bloqueados = 0;
  int errores = 0;

  for (final turno in candidatos) {
    final empleadoId = obtenerFirebaseIdEmpleado(
      turno.employeeId,
    );

    if (empleadoId == null) {
      errores++;
      debugPrint(
        'ERROR: turno ${turno.id} sin empleado Firebase',
      );
      continue;
    }

    try {
      final resultado = await servicio.validarTurnoFirebase(
        empleadoId: empleadoId,
        fecha: turno.day,
        horaInicio: turno.start,
        horaFin: turno.end,
        horasContratadas:
            employee(turno.employeeId).weeklyHours,
      );

      debugPrint(
        'TURNO ${turno.id} | $resultado',
      );

      if (resultado.startsWith('VALIDA')) {
        compatibles++;
      } else if (resultado.startsWith('ADVERTENCIA')) {
        advertencias++;
      } else {
        bloqueados++;
      }
    } catch (e) {
      errores++;
      debugPrint(
        'ERROR comprobando turno ${turno.id}: $e',
      );
    }
  }

  debugPrint('--- RESULTADOS DE CONFLICTOS ---');
  debugPrint('Compatibles con datos remotos: $compatibles');
  debugPrint('Advertencias remotas: $advertencias');
  debugPrint('Bloqueados por datos remotos: $bloqueados');
  debugPrint('Errores de comprobación: $errores');
}





void comprobarTurnosPendientes() {
  debugPrint('--- ESTADO DE TURNOS LOCALES ---');

  int sincronizados = 0;
  int pendientes = 0;

  for (final turno in shifts) {
    if (turno.firebaseId != null &&
        turno.firebaseId!.isNotEmpty) {
      sincronizados++;
    } else {
      pendientes++;

final duracion = turno.end - turno.start;

if (duracion > 12 || duracion <= 0) {
  debugPrint(
    '⚠️ REVISAR TURNO ${turno.id}: '
    '$duracion horas asignadas a '
    '${employeeName(turno.employeeId)}',
  );
}

      
debugPrint(
  'Pendiente: turno ${turno.id} | '
  'Empleado: ${employeeName(turno.employeeId)} | '
  'Fecha: ${dateLabel(turno.day)} | '
  'Horario: ${hourLabel(turno.start)} - ${hourLabel(turno.end)} | '
  'Hotel: ${obtenerFirebaseIdHotel(turno.hotelId) ?? "DESCONOCIDO"}',
);

    }
  }

  debugPrint('Turnos vinculados a Firebase: $sincronizados');
  debugPrint('Turnos pendientes de migración: $pendientes');
}

Future<void> comprobarTurnosFirebase() async {
  try {
    final turnos = await TurnoService()
        .obtenerTurnos()
        .first;

    debugPrint('--- TURNOS DE FIREBASE ---');

    for (final turno in turnos) {
      debugPrint(
        'Empleado: ${turno.empleadoId} | '
        'Fecha: ${turno.fecha.day}/${turno.fecha.month}/${turno.fecha.year} | '
        'Horario: ${turno.horaInicio}:00 - ${turno.horaFin}:00',
      );
    }
  } catch (e) {
    debugPrint('Error leyendo turnos de Firebase: $e');
  }
}

void incorporarTurnoDesdeFirebase(TurnoFirebase datos) {
  // Evitar duplicados por identificador de Firebase.
  if (shifts.any((s) => s.firebaseId == datos.id)) {
    return;
  }

  // Localizar al empleado correcto.
  final coincidencias = employees
      .where((e) => e.firebaseId == datos.empleadoId)
      .toList();

  if (coincidencias.length != 1) {
    debugPrint('Empleado no disponible: ${datos.empleadoId}');
    return;
  }

  final empleado = coincidencias.first;

  final hotelId = switch (datos.hotelId) {
    'centro' => 0,
    'jardines' => 1,
    'mirador' => 2,
    _ => -1,
  };

  if (hotelId == -1 || empleado.hotelId != hotelId) {
    debugPrint('Hotel incorrecto para el turno ${datos.id}');
    return;
  }

  // No asociar automáticamente turnos ambiguos.
  final equivalentes = shifts.where((s) =>
      s.employeeId == empleado.id &&
      DateUtils.isSameDay(s.day, datos.fecha) &&
      s.start == datos.horaInicio &&
      s.end == datos.horaFin
  ).toList();

  if (equivalentes.isNotEmpty) {
    debugPrint(
      'Turno equivalente local detectado. '
      'Requiere revisión: ${datos.id}',
    );
    return;
  }

final validacion = validate(
  empleado.id,
  datos.fecha,
  datos.horaInicio,
  datos.horaFin,
);

if (validacion.state == 'BLOQUEADA') {
  debugPrint(
    'Turno de Firebase bloqueado: ${datos.id} '
    'Motivo: ${validacion.message}',
  );
  return;
}

if (validacion.state == 'ADVERTENCIA') {
  debugPrint(
    'Advertencia en turno de Firebase: ${datos.id} '
    'Motivo: ${validacion.message}',
  );
}

  // Reservar un identificador local que no esté ocupado.
  while (shifts.any((s) => s.id == _nextId)) {
    _nextId++;
  }

  shifts.add(
    Shift(
      _nextId++,
      empleado.id,
      DateUtils.dateOnly(datos.fecha),
      datos.horaInicio,
      datos.horaFin,
      datos.departamento,
      hotelId,
      firebaseId: datos.id,
    ),
  );

  notifyListeners();
  saveLocalData();

  debugPrint('Turno incorporado desde Firebase: ${datos.id}');
}

void iniciarSincronizacionTurnos() {
  // Evitar varias escuchas simultáneas.
  if (turnosSubscription != null) return;

  turnosSubscription = TurnoService().obtenerTurnos().listen(
    (turnosFirebase) {
      debugPrint('--- SINCRONIZACIÓN DE TURNOS ---');

      for (final turno in turnosFirebase) {

final coincidencias = employees.where(
  (e) => e.firebaseId == turno.empleadoId,
).toList();

if (coincidencias.isEmpty) {
  debugPrint(
    'Empleado no encontrado para el turno ${turno.id}',
  );
  continue;
}

final empleado = coincidencias.first;



final turnoExistente = shifts.where((s) {
  return s.employeeId == empleado.id &&
      DateUtils.isSameDay(s.day, turno.fecha) &&
      s.start == turno.horaInicio &&
      s.end == turno.horaFin;
}).toList();

if (turnoExistente.isNotEmpty) {
  debugPrint(
    'ID Firebase guardado en el turno local: '
    '${turnoExistente.first.firebaseId}',
  );
} else {
  debugPrint(
    'Turno de Firebase pendiente de incorporar: '
    '${turno.id}',
  );
}
if (turnoExistente.isEmpty) {
  incorporarTurnoDesdeFirebase(turno);
}


debugPrint(
  'Turno vinculado correctamente: '
  '${empleado.name} | '
  'ID local: ${empleado.id} | '
  'ID Firebase: ${turno.empleadoId}',
);

        debugPrint(
          'Firebase ID: ${turno.id} | '
          'Empleado: ${turno.empleadoId} | '
          'Hotel: ${turno.hotelId} | '
          'Fecha: ${turno.fecha.day}/${turno.fecha.month}/${turno.fecha.year}',
        );
      }
    },
    onError: (error) {
      debugPrint('Error sincronizando turnos: $error');
    },
  );
}


void iniciarSincronizacionEmpleados() {
  // Evitar crear varias conexiones simultáneas.
  if (empleadosSubscription != null) return;

  empleadosSubscription =
      EmpleadoService().obtenerEmpleados().listen(
    
(empleadosFirebase) {
  for (final datos in empleadosFirebase) {
    incorporarEmpleadoDesdeFirebase(datos);
  }

comprobarTurnosPendientes();
comprobarCandidatosMigracion();
comprobarTurnosListosMigracion();
comprobarDuplicadosFirebase();
comprobarConflictosMigracionFirebase();


debugPrint('--- EMPLEADOS DEL CALENDARIO ---');

for (final e in employees) {
  debugPrint(
    'ID: ${e.id} | Nombre: ${e.name} | Firebase: ${e.firebaseId}',
  );
}

},

    onError: (error) {
      debugPrint(
        'Error sincronizando empleados: $error',
      );
    },
  );





}
Future<void> detenerSincronizacionEmpleados() async {
  final subscription = empleadosSubscription;
  empleadosSubscription = null;
  await subscription?.cancel();
}

Future<void> detenerSincronizacionTurnos() async {
  final subscription = turnosSubscription;
  turnosSubscription = null;

  await subscription?.cancel();
}


void actualizarEmpleadoDesdeFirebase(EmpleadoFirebase datos) {
  final encontrados = employees.where(
    (e) => e.firebaseId == datos.id,
  );

  if (encontrados.isEmpty) return;

  final empleado = encontrados.first;

  final hotelId = switch (datos.hotelId) {
    'centro' => 0,
    'jardines' => 1,
    'mirador' => 2,
    _ => empleado.hotelId,
  };

  empleado.name = datos.nombre;
  empleado.department = datos.departamento;
  empleado.weeklyHours = datos.horasSemanales;
  empleado.hotelId = hotelId;

  notifyListeners();
}

void incorporarEmpleadoDesdeFirebase(EmpleadoFirebase datos) {
  // Si el empleado ya existe, actualizamos sus datos.
  if (employees.any((e) => e.firebaseId == datos.id)) {
    actualizarEmpleadoDesdeFirebase(datos);
    return;
  }

  // Identificar el hotel.
  final hotelId = switch (datos.hotelId) {
    'centro' => 0,
    'jardines' => 1,
    'mirador' => 2,
    _ => -1,
  };

  if (hotelId == -1) return;

  // Recuperar un ID guardado o asignar uno nuevo.
  int? idLocal = _idsLocalesFirebase[datos.id];

  if (idLocal == null) {
    final idsOcupados = {
      ...employees.map((e) => e.id),
      ..._idsLocalesFirebase.values,
    };

    while (idsOcupados.contains(_nextEmployeeId)) {
      _nextEmployeeId++;
    }

    idLocal = _nextEmployeeId++;
    _idsLocalesFirebase[datos.id] = idLocal;
  }

  // No reutilizar un ID que ya pertenezca a otro empleado.
  if (employees.any((e) => e.id == idLocal)) return;

  // Obtener las iniciales del nombre.
  final partes = datos.nombre.trim().split(RegExp(r'\s+'));

  final iniciales = partes
      .where((parte) => parte.isNotEmpty)
      .take(2)
      .map((parte) => parte[0].toUpperCase())
      .join();

  // Incorporar el empleado al calendario.
  employees.add(
    Employee(
      idLocal,
      datos.nombre,
      datos.departamento,
      datos.horasSemanales,
      iniciales,
      hotelId,
      firebaseId: datos.id,
    ),
  );

  notifyListeners();
  saveLocalData();
}

  

final employees = <Employee>[
  Employee(
    1, 'Rafael Pérez Díaz', 'Recepción', 40, 'RP', 0,
    firebaseId: 'rafael_perez_diaz',
  ),
  Employee(
    2, 'Mariano García Gutiérrez', 'Recepción', 40, 'MG', 0,
    firebaseId: 'mariano_garcia_gutierrez',
  ),
  Employee(
    3, 'Nuria Fernández Pajares', 'Restauración', 30, 'NF', 1,
    firebaseId: 'nuria_fernandez_pajares',
  ),
  Employee(
    4, 'Julia García Fernández', 'Recepción', 40, 'JG', 2,
    firebaseId: 'julia_garcia_fernandez',
  ),
];



  final shifts = <Shift>[];
  final absences = <Absence>[];
  final swaps = <Swap>[];
  final history = <String>[];
  int _nextId = 100;

int _nextEmployeeId = 5;

final Map<String, int> _idsLocalesFirebase = {};


  DemoStore() {
    final today = DateUtils.dateOnly(DateTime.now());
    shifts.addAll([
      Shift(1, 1, today, 8, 16, 'Recepción', 0),
      Shift(2, 2, today, 16, 23, 'Recepción', 0),
      Shift(3, 3, today.add(const Duration(days: 1)), 9, 15, 'Restauración', 1),
      Shift(4, 4, today.add(const Duration(days: 1)), 8, 14, 'Limpieza', 2),
      Shift(5, 1, today.add(const Duration(days: 2)), 8, 16, 'Recepción', 0),
    ]);
    history.add('Cuadrante de ejemplo inicializado');
    loadLocalData();

String? obtenerIdMigracion(Shift turno) {
  final empleadoId = obtenerFirebaseIdEmpleado(
    turno.employeeId,
  );

  if (empleadoId == null) return null;

  final fecha =
      '${turno.day.year.toString().padLeft(4, '0')}'
      '${turno.day.month.toString().padLeft(2, '0')}'
      '${turno.day.day.toString().padLeft(2, '0')}';

  return 'migracion_v1_${empleadoId}_$fecha'
      '_${turno.id}';
}

Map<String, dynamic>? prepararTurnoParaFirebase(
  Shift turno,
) {
  final empleadoId = obtenerFirebaseIdEmpleado(
    turno.employeeId,
  );

  final hotelId = obtenerFirebaseIdHotel(
    turno.hotelId,
  );

  final idMigracion = obtenerIdMigracion(turno);

  if (empleadoId == null ||
      hotelId == null ||
      idMigracion == null) {
    return null;
  }

  final fecha =
      '${turno.day.year.toString().padLeft(4, '0')}-'
      '${turno.day.month.toString().padLeft(2, '0')}-'
      '${turno.day.day.toString().padLeft(2, '0')}';

  return {
    'idMigracion': idMigracion,
    'empleadoId': empleadoId,
    'hotelId': hotelId,
    'departamento': turno.department,
    'fecha': fecha,
    'horaInicio': turno.start,
    'horaFin': turno.end,
    'activo': true,
  };
}


  }

  Future<void> loadLocalData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonText = prefs.getString('legado_demo_v2');
      if (jsonText == null) return;
      final data = jsonDecode(jsonText) as Map<String, dynamic>;
      for (final item in (data['photos'] as Map<String, dynamic>? ?? {}).entries) {
        final found = employees.where((e) => e.id.toString() == item.key);
        if (found.isNotEmpty && item.value is String) found.first.photoBase64 = item.value as String;
      }
      shifts
        ..clear()
        ..addAll((data['shifts'] as List<dynamic>? ?? []).map((raw) {
          final v = raw as Map<String, dynamic>;
          final employeeId = v['employeeId'] as int;
          
return Shift(
  v['id'] as int,
  employeeId,
  DateTime.parse(v['day'] as String),
  v['start'] as int,
  v['end'] as int,
  v['department'] as String,
  (v['hotelId'] as int?) ?? employee(employeeId).hotelId,
  firebaseId: v['firebaseId'] as String?,
);

        }));
      absences
        ..clear()
        ..addAll((data['absences'] as List<dynamic>? ?? []).map((raw) {
          final v = raw as Map<String, dynamic>;
          return Absence(v['employeeId'] as int, DateTime.parse(v['day'] as String), v['reason'] as String);
        }));
      swaps
        ..clear()
        ..addAll((data['swaps'] as List<dynamic>? ?? []).map((raw) {
          final v = raw as Map<String, dynamic>;
          return Swap(v['fromId'] as int, v['toId'] as int, v['shiftId'] as int)
            ..approved = v['approved'] == true
            ..rejected = v['rejected'] == true;
        }));
      history
        ..clear()
        ..addAll((data['history'] as List<dynamic>? ?? []).cast<String>());
      _nextId = (data['nextId'] as int?) ?? 100;

_nextEmployeeId =
    (data['nextEmployeeId'] as num?)?.toInt() ?? 5;

_idsLocalesFirebase.clear();

final idsGuardados =
    data['idsLocalesFirebase'] as Map<String, dynamic>? ?? {};

for (final entry in idsGuardados.entries) {
  if (entry.value is num) {
    _idsLocalesFirebase[entry.key] =
        (entry.value as num).toInt();
  }
}

      notifyListeners();
    } catch (_) { /* Los datos de demostración siguen disponibles si la carga falla. */ }
  }

  Future<void> saveLocalData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('legado_demo_v2', jsonEncode({

'shifts': [
  for (final s in shifts)
    {
      'id': s.id,
      'employeeId': s.employeeId,
      'day': s.day.toIso8601String(),
      'start': s.start,
      'end': s.end,
      'department': s.department,
      'hotelId': s.hotelId,
      'firebaseId': s.firebaseId,
    }
],

        'photos': {for (final e in employees) if (e.photoBase64 != null) '${e.id}': e.photoBase64},
        'absences': [for (final a in absences) {'employeeId': a.employeeId, 'day': a.day.toIso8601String(), 'reason': a.reason}],
        'swaps': [for (final v in swaps) {'fromId': v.fromId, 'toId': v.toId, 'shiftId': v.shiftId, 'approved': v.approved, 'rejected': v.rejected}],
        'history': history,
        'nextId': _nextId,
        'nextEmployeeId': _nextEmployeeId,
        'idsLocalesFirebase': _idsLocalesFirebase,

      }));
    } catch (_) { /* Demostración sin persistencia si el sistema no permite guardar. */ }
  }

  Future<String?> pickEmployeePhoto(int employeeId) async {
    try {
      // En escritorio abrimos directamente el diálogo de archivos nativo.
      // Evitamos los parámetros de reducción de image_picker no soportados en macOS.
      const types = XTypeGroup(
        label: 'Imágenes',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
        uniformTypeIdentifiers: ['public.jpeg', 'public.png', 'org.webmproject.webp'],
      );
      final picked = await openFile(acceptedTypeGroups: [types]);
      if (picked == null) return 'No se ha seleccionado ninguna fotografía.';
      final bytes = await picked.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return 'No se pudo leer la imagen seleccionada.';
      final thumbnail = img.copyResize(decoded, width: 320);
      employee(employeeId).photoBase64 = base64Encode(img.encodeJpg(thumbnail, quality: 72));
      notifyListeners();
      await saveLocalData();
      return null;
    } catch (e) {
      return 'No se pudo seleccionar la foto: $e';
    }
  }

  Employee employee(int id) => employees.firstWhere((e) => e.id == id);

String? obtenerFirebaseIdEmpleado(int employeeId) {
  final coincidencias = employees.where(
    (e) => e.id == employeeId,
  );

  if (coincidencias.length != 1) {
    return null;
  }

  final firebaseId = coincidencias.first.firebaseId;

  if (firebaseId == null || firebaseId.isEmpty) {
    return null;
  }

  return firebaseId;
}

String? obtenerFirebaseIdHotel(int hotelId) {
  return switch (hotelId) {
    0 => 'centro',
    1 => 'jardines',
    2 => 'mirador',
    _ => null,
  };
}



String employeeName(int id) {
  for (final empleado in employees) {
    if (empleado.id == id) {
      return empleado.name;
    }
  }

  return 'Empleado no encontrado (ID: $id)';
}

  bool sameDay(DateTime a, DateTime b) => DateUtils.isSameDay(a, b);
  int minutesFromEpochDay(DateTime day, int hour) =>
      DateUtils.dateOnly(day).millisecondsSinceEpoch ~/ 60000 + hour * 60;

  // Three states from ResultadoValidacion: VALIDA, ADVERTENCIA, BLOQUEADA.
  Validation validate(int employeeId, DateTime date, int start, int end, {int? ignoreShiftId}) {
    if (start >= end) return const Validation('BLOQUEADA', 'La hora de fin debe ser posterior al inicio.');
    if (absences.any((a) => a.employeeId == employeeId && sameDay(a.day, date))) {
      return const Validation('BLOQUEADA', 'El empleado tiene una ausencia registrada ese día.');
    }
    final begin = minutesFromEpochDay(date, start);
    final finish = minutesFromEpochDay(date, end);
    for (final other in shifts.where((s) => s.employeeId == employeeId && s.id != ignoreShiftId)) {
      final ob = minutesFromEpochDay(other.day, other.start);
      final of = minutesFromEpochDay(other.day, other.end);
      if (begin < of && finish > ob) {
        return const Validation('BLOQUEADA', 'Solapamiento con otro turno asignado (RN01).');
      }
      final separation = begin >= of ? begin - of : ob - finish;
      if (separation >= 0 && separation < 12 * 60) {
        return const Validation('BLOQUEADA', 'No se respetan 12 horas de descanso (RN02).');
      }
    }
    final monday = DateUtils.dateOnly(date).subtract(Duration(days: date.weekday - 1));
    final sunday = monday.add(const Duration(days: 7));
    final weekly = shifts.where((s) => s.employeeId == employeeId && s.id != ignoreShiftId &&
        !s.day.isBefore(monday) && s.day.isBefore(sunday))
        .fold<int>(0, (sum, s) => sum + s.end - s.start);
    if (weekly + end - start > employee(employeeId).weeklyHours) {
      return const Validation('ADVERTENCIA', 'La jornada semanal contratada se supera (RN03).');
    }
    return const Validation('VALIDA', 'Asignación compatible con las reglas comprobadas.');
  }


Validation comprobarNuevoTurno(
  int employeeId,
  DateTime day,
  int start,
  int end,
) {
  return validate(employeeId, day, start, end);
}


  Validation addShift(int employeeId, DateTime day, int start, int end) {
    final result = validate(employeeId, day, start, end);
    if (result.state == 'BLOQUEADA') return result;
    shifts.add(Shift(_nextId++, employeeId, DateUtils.dateOnly(day), start, end, employee(employeeId).department, employee(employeeId).hotelId));
    history.insert(0, 'Turno asignado a ${employeeName(employeeId)} · ${dateLabel(day)} · ${hourLabel(start)}–${hourLabel(end)}');
    notifyListeners();
    saveLocalData();
    return result;
  }

  void addAbsence(int employeeId, DateTime date, String reason) {
    absences.add(Absence(employeeId, DateUtils.dateOnly(date), reason));
    history.insert(0, 'Ausencia de ${employeeName(employeeId)} · ${dateLabel(date)}');
    notifyListeners();
    saveLocalData();
  }

  void requestSwap(int fromId, int toId, int shiftId) {
    swaps.add(Swap(fromId, toId, shiftId));
    history.insert(0, 'Intercambio solicitado por ${employeeName(fromId)}');
    notifyListeners();
    saveLocalData();
  }

  Validation approveSwap(Swap swap) {
    final match = shifts.where((s) => s.id == swap.shiftId).toList();
    if (match.isEmpty) return const Validation('BLOQUEADA', 'Turno no encontrado.');
    final shift = match.first;
    final result = validate(swap.toId, shift.day, shift.start, shift.end);
    if (result.state == 'BLOQUEADA') return result;
    shifts.remove(shift);
    shifts.add(Shift(shift.id, swap.toId, shift.day, shift.start, shift.end, shift.department, employee(swap.toId).hotelId));
    swap.approved = true;
    history.insert(0, 'Intercambio aprobado: ${employeeName(swap.fromId)} → ${employeeName(swap.toId)}');
    notifyListeners();
    saveLocalData();
    return result;
  }

  void rejectSwap(Swap swap) {
    swap.rejected = true;
    notifyListeners();
    saveLocalData();
  }
}

class Validation {
  const Validation(this.state, this.message);
  final String state, message;
}

String dateLabel(DateTime date) => '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
String hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

class LegadoApp extends StatefulWidget {
  const LegadoApp({super.key});
  @override
  State<LegadoApp> createState() => _LegadoAppState();
}

class _LegadoAppState extends State<LegadoApp> {
  
final store = DemoStore();
String? account;
String? rolCuenta;
String? empleadoFirebaseId;

bool get isManager => rolCuenta == 'responsable';

int? get currentEmployeeId {
  if (isManager || empleadoFirebaseId == null) {
    return null;
  }

  for (final empleado in store.employees) {
    if (empleado.firebaseId == empleadoFirebaseId) {
      return empleado.id;
    }
  }

  return null;
}

Future<void> cerrarSesion() async {
  await store.detenerSincronizacionEmpleados();
  await store.detenerSincronizacionTurnos();
  await FirebaseAuth.instance.signOut();

  if (!mounted) return;

  setState(() {
    account = null;
    rolCuenta = null;
    empleadoFirebaseId = null;
  });
}

// Cuenta de prueba: Lucía
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Legado · Gestión de turnos',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: cream,
      colorScheme: ColorScheme.fromSeed(seedColor: purple, surface: cream),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(fontWeight: FontWeight.w800, color: navy),
        headlineSmall: TextStyle(fontWeight: FontWeight.w800, color: navy),
        titleLarge: TextStyle(fontWeight: FontWeight.w700, color: navy),
        bodyMedium: TextStyle(color: ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(
        backgroundColor: navy, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      )),
    ),
     home: account == null
        ? LoginScreen(
            onLogin: (value) {
              setState(() {
                account = value.email;
                rolCuenta = value.rol;
                empleadoFirebaseId = value.empleadoId;
              });

              if (value.rol == 'responsable') {
                try {
                  store.comprobarPermisosFirebase();
                  store.iniciarSincronizacionEmpleados();
                  store.iniciarSincronizacionTurnos();
                } catch (e, stackTrace) {
                  debugPrint('Error preparando el calendario: $e');
                  debugPrintStack(stackTrace: stackTrace);
                }
              }
            },
          )
                : isManager
            ? HomeScreen(
                store: store,
                account: account!,
                isManager: true,
                currentEmployeeId: null,
                onLogout: cerrarSesion,
              )
            : EmployeeHome(
                onLogout: cerrarSesion,
              ),
  );
}
            



class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onLogin});
  final ValueChanged<({
  String email,
  String rol,
  String? empleadoId,
})> onLogin;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool hidden = true;
  String? error;
  @override
  void dispose() { email.dispose(); password.dispose(); super.dispose(); }
  
Future<void> login() async {
  final user = email.text.trim().toLowerCase();

  setState(() => error = null);

  try {
    final credential = await FirebaseAuth.instance
        .signInWithEmailAndPassword(
      email: user,
      password: password.text,
    );

    if (!mounted) return;

final usuarioFirebase = credential.user;

if (usuarioFirebase != null) {
  await usuarioFirebase.reload();

  final usuarioActualizado = FirebaseAuth.instance.currentUser;
  debugPrint('Correo verificado: ${usuarioActualizado?.emailVerified}');

  if (usuarioActualizado != null &&
      !usuarioActualizado.emailVerified) {
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    setState(() {
      error = 'Debes verificar tu correo electrónico '
          'antes de iniciar sesión.';
    });

    return;
  }
}


    
if (credential.user != null) {
  final uid = credential.user!.uid;

  final documento = await FirebaseFirestore.instance
      .collection('usuarios')
      .doc(uid)
      .get();

  if (!mounted) return;

  

if (!documento.exists) {
  try {
    final activado =
        await InvitacionService().activarPerfilEmpleado();

    // Todavía no entramos en la aplicación:
    // primero completaremos la vinculación con Cuadrantes.
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    setState(() {
      error = activado
          ? '¡Cuenta activada correctamente! '
              'Tu perfil de empleado ya está vinculado. '
              'El acceso a tus turnos estará disponible '
              'cuando terminemos la configuración.'
          : 'No se pudo activar tu cuenta. '
              'Comprueba que el correo esté verificado '
              'y que tengas una invitación autorizada.';
    });
  } catch (e) {
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    setState(() {
      error = 'Error al activar la cuenta: $e';
    });
  }

  return;
}



  final datos = documento.data()!;
  final nombre = datos['nombre'];
  final rol = datos['rol'];
  final activo = datos['activo'];

  
if (activo != true) {
  await FirebaseAuth.instance.signOut();

  if (!mounted) return;

  setState(() {
    error = 'Esta cuenta está desactivada.';
  });

  return;
}


  
debugPrint('Perfil encontrado: $nombre');
debugPrint('Rol registrado: $rol');


if (rol != 'responsable' && rol != 'empleado') {
  await FirebaseAuth.instance.signOut();

  if (!mounted) return;

  setState(() {
    error = 'Tu cuenta no tiene un rol autorizado.';
  });

  return;
}



widget.onLogin((
  email: user,
  rol: rol as String,
  empleadoId: rol == 'empleado'
      ? datos['empleadoId'] as String?
      : null,
));


}

  } on FirebaseAuthException catch (e) {
    if (!mounted) return;

    setState(() {
      error = switch (e.code) {
        'invalid-email' => 'El correo no es válido.',
        'invalid-credential' || 'wrong-password' ||
        'user-not-found' => 'Correo o contraseña incorrectos.',
        'user-disabled' => 'Esta cuenta está deshabilitada.',
        _ => 'No se pudo iniciar sesión: ${e.code}',
      };
    });
  
} catch (e) {
  // Si se ha iniciado una sesión parcialmente,
  // la cerramos antes de mostrar el error.
  await FirebaseAuth.instance.signOut();

  if (!mounted) return;

  setState(() {
    error = 'No se pudo completar el inicio de sesión: $e';
  });
}

}

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 18),
        Center(child: Container(width: 72, height: 72, decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(23)),
          child: const Icon(Icons.apartment_rounded, color: gold, size: 40))),
        const SizedBox(height: 26),
        const Text('HOTELES LEGADO', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: purple, letterSpacing: 3, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        const Text('Bienvenido de nuevo', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 30, color: navy, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('Tu equipo, tus turnos, todo en un lugar.', textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 15)),
        const SizedBox(height: 36),
        const Text('Correo corporativo', style: TextStyle(color: navy, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(controller: email, keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.mail_outline), hintText: 'nombre@legado.es')),
        const SizedBox(height: 20),
        const Text('Contraseña', style: TextStyle(color: navy, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(controller: password, obscureText: hidden, onSubmitted: (_) => login(),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.lock_outline), hintText: 'Tu contraseña',
            suffixIcon: IconButton(onPressed: () => setState(() => hidden = !hidden),
              icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined)))),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Colors.red))),
        const SizedBox(height: 24),
        
ElevatedButton(
  onPressed: login,
  child: const Text('Entrar en mi cuenta'),
),
const SizedBox(height: 12),
TextButton.icon(
  
onPressed: () {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) => const RegistroEmpleadoPage(),
    ),
  );
},

  icon: const Icon(Icons.person_add_alt_1_outlined),
  label: const Text('¿Eres empleado? Crear cuenta'),
),
const SizedBox(height: 26),

      
        const SizedBox(height: 22),
        const Text('Aplicación en desarrollo · Acceso mediante Firebase Authentication', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: muted)),
      ]),
    )))),
  );
}



class EmployeeHome extends StatefulWidget {
  const EmployeeHome({
    super.key,
    required this.onLogout,
  });

  final VoidCallback onLogout;

  @override
  State<EmployeeHome> createState() => _EmployeeHomeState();
}

class _EmployeeHomeState extends State<EmployeeHome> {
  int paginaSeleccionada = 0;

  static const titulos = [
    'Mis turnos',
    'Ausencias',
    'Intercambios',
    'Mi perfil',  
  ];

  static const iconos = [
    Icons.calendar_month_rounded,
    Icons.event_busy_rounded,
    Icons.swap_horiz_rounded,
    Icons.person_outline_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final usuario = FirebaseAuth.instance.currentUser;

    if (usuario == null) {
      return const Scaffold(
        body: Center(
          child: Text('No hay una sesión activa.'),
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('usuarios')
          .doc(usuario.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(
              child: Text('No se pudo cargar tu perfil.'),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final datos = snapshot.data!.data();

        if (datos == null ||
            datos['rol'] != 'empleado' ||
            datos['activo'] != true) {
          return const Scaffold(
            body: Center(
              child: Text('Perfil de empleado no disponible.'),
            ),
          );
        }

        final nombre =
            datos['nombre'] as String? ?? 'Empleado';

        final empleadoId =
            datos['empleadoId'] as String?;

        if (empleadoId == null || empleadoId.isEmpty) {
          return const Scaffold(
            body: Center(
              child: Text('No hay un empleado vinculado.'),
            ),
          );
        }

        Widget paginaActual() {
          switch (paginaSeleccionada) {
            case 0:
              return StreamBuilder<
                  QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('turnos')
                    .where(
                      'empleadoId',
                      isEqualTo: empleadoId,
                    )
                    .snapshots(),
                builder: (context, turnosSnapshot) {
                  if (turnosSnapshot.hasError) {
                    return const Center(
                      child: Text(
                        'No se pudieron cargar tus turnos.',
                      ),
                    );
                  }

                  if (!turnosSnapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  final turnos = turnosSnapshot.data!.docs
                      .where(
                        (doc) => doc.data()['activo'] == true,
                      )
                      .toList();

                  if (turnos.isEmpty) {
                    return const Center(
                      child: Text(
                        'Todavía no tienes turnos asignados.',
                      ),
                    );
                  }

                  return CalendarioEmpleado(
                    turnos: turnos,
                  );
                },
              );

            case 1:
              return AusenciasEmpleado(
                empleadoId: empleadoId,
              );

            case 2:
              return IntercambiosEmpleado(
                empleadoId: empleadoId,
              );

case 3:
  return Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: [
        
FotoPerfilEmpleado(
  empleadoId: empleadoId,
),

        const SizedBox(height: 20),
        Text(
          nombre,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: navy,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          usuario.email ?? '',
          style: const TextStyle(color: muted),
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 16),
        const ListTile(
          leading: Icon(
            Icons.verified_user_outlined,
            color: purple,
          ),
          title: Text('Tipo de cuenta'),
          subtitle: Text('Empleado'),
        ),
        const SizedBox(height: 12),
        
      ],
    ),
  );


            default:
              return const SizedBox.shrink();
          }
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final esEscritorio =
                constraints.maxWidth >= 850;

            return Scaffold(
              backgroundColor: cream,
              body: SafeArea(
                child: Row(
                  children: [
                    if (esEscritorio)
                      NavigationRail(
                        selectedIndex: paginaSeleccionada,
                        extended:
                            constraints.maxWidth >= 1100,
                        backgroundColor: Colors.white,
                        indicatorColor:
                            peach.withValues(alpha: 0.45),
                        onDestinationSelected: (index) {
                          setState(() {
                            paginaSeleccionada = index;
                          });
                        },
                        leading: const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: 18,
                          ),
                          child: Icon(
                            Icons.apartment_rounded,
                            color: purple,
                            size: 30,
                          ),
                        ),
                        destinations: List.generate(
                          titulos.length,
                          (index) =>
                              NavigationRailDestination(
                            icon: Icon(iconos[index]),
                            label: Text(titulos[index]),
                          ),
                        ),
                      ),

                    Expanded(
                      child: Column(
                        children: [
                          Container(
                            color: Colors.white,
                            padding:
                                const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.apartment_rounded,
                                  color: purple,
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text(
                                    'LEGADO  /  MI ESPACIO',
                                    style: TextStyle(
                                      fontSize: 12,
                                      letterSpacing: 2,
                                      fontWeight:
                                          FontWeight.w800,
                                      color: navy,
                                    ),
                                  ),
                                ),
                                if (esEscritorio)
                                  Text(
                                    nombre,
                                    style: const TextStyle(
                                      color: muted,
                                    ),
                                  ),
                                IconButton(
                                  onPressed: widget.onLogout,
                                  tooltip: 'Cerrar sesión',
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    color: navy,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(
                                  maxWidth: 1100,
                                ),
                                child: ListView(
                                  padding:
                                      const EdgeInsets.all(24),
                                  children: [
                                    Container(
                                      padding:
                                          const EdgeInsets.all(24),
                                      decoration: BoxDecoration(
                                        color: navy,
                                        borderRadius:
                                            BorderRadius.circular(22),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '¡Hola, $nombre!',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 27,
                                              fontWeight:
                                                  FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'Tus turnos y solicitudes, '
                                            'todo en un lugar.',
                                            style: TextStyle(
                                              color: Colors.white70,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 28),

                                    Text(
                                      titulos[paginaSeleccionada],
                                      style: const TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.bold,
                                        color: navy,
                                      ),
                                    ),

                                    const SizedBox(height: 20),

                                    paginaActual(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              bottomNavigationBar: esEscritorio
                  ? null
                  : NavigationBar(
                      selectedIndex: paginaSeleccionada,
                      indicatorColor:
                          peach.withValues(alpha: 0.45),
                      onDestinationSelected: (index) {
                        setState(() {
                          paginaSeleccionada = index;
                        });
                      },
                      destinations: List.generate(
                        titulos.length,
                        (index) => NavigationDestination(
                          icon: Icon(iconos[index]),
                          label: titulos[index],
                        ),
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}





class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, required this.account, required this.isManager, required this.currentEmployeeId, required this.onLogout});
  final DemoStore store;
  final String account;
  final int? currentEmployeeId;
  final bool isManager;
  final VoidCallback onLogout;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  static const icons = [Icons.space_dashboard_rounded, Icons.calendar_month_rounded,
    Icons.people_alt_rounded, Icons.event_busy_rounded, Icons.swap_horiz_rounded];
  static const labels = ['Inicio', 'Cuadrantes', 'Equipo', 'Ausencias', 'Intercambios'];
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: widget.store, builder: (context, _) => LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 850;
      final pages = <Widget>[
        Overview(store: widget.store, isManager: widget.isManager, employeeId: widget.currentEmployeeId, onGoTo: (index) => setState(() => tab = index)),
        SchedulePage(store: widget.store, isManager: widget.isManager, employeeId: widget.currentEmployeeId),
        TeamPage(store: widget.store, isManager: widget.isManager, employeeId: widget.currentEmployeeId),
        AbsencesPage(store: widget.store, isManager: widget.isManager, employeeId: widget.currentEmployeeId),
        SwapsPage(store: widget.store, isManager: widget.isManager, employeeId: widget.currentEmployeeId),
      ];
      final content = Column(children: [
        Container(color: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12), child: Row(children: [
          const Icon(Icons.apartment_rounded, color: purple), const SizedBox(width: 10),
          const Expanded(child: Text('LEGADO  /  STAFF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2, color: navy))),
          Text(widget.isManager ? 'Maria Garcia Fernandez' : 'Empleado', style: const TextStyle(color: muted)),
          IconButton(onPressed: widget.onLogout, tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout_rounded, color: navy)),
        ])),
        Expanded(child: pages[tab]),
      ]);
      return Scaffold(
        body: SafeArea(child: Row(children: [
          if (wide) NavigationRail(
            selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i),
            extended: c.maxWidth >= 1100,
            backgroundColor: Colors.white, indicatorColor: peach.withValues(alpha: .45),
            destinations: List.generate(labels.length, (i) => NavigationRailDestination(icon: Icon(icons[i]), label: Text(labels[i]))),
          ),
          Expanded(child: content),
        ])),
        bottomNavigationBar: wide ? null : NavigationBar(
          selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i),
          indicatorColor: peach.withValues(alpha: .55),
          destinations: List.generate(labels.length, (i) => NavigationDestination(icon: Icon(icons[i]), label: labels[i])),
        ),
      );
    }));
  }
}

class EmployeeAvatar extends StatelessWidget {
  const EmployeeAvatar({super.key, required this.employee, this.radius = 24});
  final Employee employee;
  final double radius;
  @override
  Widget build(BuildContext context) {
    Uint8List? bytes;
    if (employee.photoBase64 != null) {
      try { bytes = base64Decode(employee.photoBase64!); } catch (_) { /* Usa iniciales. */ }
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: peach.withValues(alpha: .55),
      backgroundImage: bytes == null ? null : MemoryImage(bytes),
      child: bytes == null ? Text(employee.initials,
          style: const TextStyle(color: navy, fontWeight: FontWeight.w800)) : null,
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity, padding: padding,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFECEAE7))), child: child);
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.title, required this.subtitle, required this.children, this.action});
  final String title, subtitle;
  final List<Widget> children;
  final Widget? action;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(22), children: [
    Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 10,
      children: [Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 5),
        Text(subtitle, style: const TextStyle(color: muted)),
      ]), if (action != null) action!]),
    const SizedBox(height: 22), ...children.expand((child) => [child, const SizedBox(height: 16)]),
  ]);
}

class TinyTag extends StatelessWidget {
  const TinyTag(this.label, {super.key, this.color = purple});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .11), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)));
}

class Overview extends StatelessWidget {
  const Overview({super.key, required this.store, required this.isManager, required this.employeeId, required this.onGoTo});
  final DemoStore store;
  final bool isManager;
  final int? employeeId;
  final ValueChanged<int> onGoTo;
  @override
  Widget build(BuildContext context) {
    
final upcoming = store.shifts.where((s) {
  final empleadoExiste = store.employees.any(
    (e) => e.id == s.employeeId,
  );

  if (!empleadoExiste) {
    return false;
  }

  return isManager || s.employeeId == employeeId;
}).toList()
  ..sort((a, b) => a.day.compareTo(b.day));

    return PageBody(title: 'Hola, ${isManager ? 'responsable' : 'equipo'} 👋',
      subtitle: 'Así va la planificación de Hoteles Legado de la Reina.', children: [
      Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [navy, Color(0xFF485B77)]), borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('TU ESPACIO DE TRABAJO', style: TextStyle(color: peach, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('Personas primero.\nTurnos organizados.', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 15),
          Text('Hoy · ${dateLabel(DateTime.now())}', style: const TextStyle(color: Colors.white70)),
        ])),
      Wrap(spacing: 12, runSpacing: 12, children: [
        metric(isManager ? 'Empleados' : 'Mi perfil', isManager ? '${store.employees.length}' : '1', Icons.groups_rounded),
        metric(isManager ? 'Turnos' : 'Mis turnos', '${upcoming.length}', Icons.schedule_rounded),
        metric('Ausencias', '${store.absences.where((a) => isManager || a.employeeId == employeeId).length}', Icons.event_busy_rounded),
        metric('Solicitudes', '${store.swaps.where((s) => !s.approved && !s.rejected && (isManager || s.fromId == employeeId)).length}', Icons.swap_horiz_rounded),
      ]),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: Text('Próximos turnos', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
          TextButton(onPressed: () => onGoTo(1), child: const Text('Ver todos'))]),
        ...upcoming.take(4).map((s) => ListTile(contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(backgroundColor: cream, child: Icon(Icons.calendar_today_outlined, color: purple)),
          title: Text(store.employeeName(s.employeeId)),
          subtitle: Text('${dateLabel(s.day)} · ${s.department}'),
          trailing: Text('${hourLabel(s.start)}–${hourLabel(s.end)}', style: const TextStyle(fontWeight: FontWeight.w700)))),
      ])),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Actividad reciente', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        const SizedBox(height: 12),
        ...((isManager ? store.history : <String>['Tu perfil muestra solamente tus turnos y solicitudes.']).take(4)).map((h) => Padding(padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [const Icon(Icons.history_rounded, color: purple, size: 20),
            const SizedBox(width: 10), Expanded(child: Text(h))]))),
      ])),
    ]);
  }
  Widget metric(String label, String value, IconData icon) => SizedBox(width: 145, child: Panel(child: Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: purple), const SizedBox(height: 12),
      Text(value, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: navy)),
      Text(label, style: const TextStyle(color: muted, fontSize: 13))])));
}

class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, required this.store, required this.isManager, required this.employeeId});
  final DemoStore store;
  final bool isManager;
  final int? employeeId;
  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  int? selectedHotel;
  DateTime visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime selectedDate = DateUtils.dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    if (!widget.isManager) {
      final mine = widget.store.shifts.where((s) => s.employeeId == widget.employeeId).toList()
        ..sort((a, b) => a.day.compareTo(b.day));
      return PageBody(title: 'Mis cuadrantes', subtitle: 'Solo se muestran los turnos de tu cuenta.',
          children: [
            Panel(child: Row(children: [const Icon(Icons.privacy_tip_outlined, color: purple),
              const SizedBox(width: 10), Expanded(child: Text('Tus turnos en ${hotels[widget.store.employee(widget.employeeId!).hotelId]}'))])),
            if (mine.isEmpty) const Panel(child: Text('No tienes turnos asignados.')),
            ...mine.map((s) => ShiftCard(shift: s, store: widget.store)),
          ]);
    }
    
if (selectedHotel == null) {
  return StreamBuilder<List<Hotel>>(
    stream: HotelService().obtenerHoteles(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return PageBody(
          title: 'Cuadrantes por hotel',
          subtitle: 'No se pudieron cargar los hoteles.',
          children: [
            Text('Error de conexión: ${snapshot.error}'),
          ],
        );
      }

      if (!snapshot.hasData) {
        return const Center(
          child: CircularProgressIndicator(),
        );
      }

      final hotelesFirebase = snapshot.data!;

      // Mantenemos los mismos índices que usan los calendarios.
      const ids = ['centro', 'jardines', 'mirador'];

      return PageBody(
        title: 'Cuadrantes por hotel',
        subtitle: 'Elige un establecimiento para abrir su calendario de turnos.',
        children: [
          for (var hotelIndex = 0; hotelIndex < ids.length; hotelIndex++)
            if (hotelesFirebase.any((h) => h.id == ids[hotelIndex]))
              InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => setState(() {
                  selectedHotel = hotelIndex;
                  visibleMonth = DateTime(
                    DateTime.now().year,
                    DateTime.now().month,
                  );
                  selectedDate = DateUtils.dateOnly(DateTime.now());
                }),
                child: Panel(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: purple.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.apartment_rounded,
                            color: purple,
                            size: 30,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hotelesFirebase
                                    .firstWhere(
                                      (h) => h.id == ids[hotelIndex],
                                    )
                                    .nombre,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: navy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${widget.store.shifts.where((s) => s.hotelId == hotelIndex).length} turnos · '
                                '${widget.store.employees.where((e) => e.hotelId == hotelIndex).length} empleados',
                                style: const TextStyle(color: muted),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right, color: purple),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      );
    },
  );
}

    final hotelIndex = selectedHotel!;
    final selectedShifts = widget.store.shifts.where((s) => s.hotelId == hotelIndex && DateUtils.isSameDay(s.day, selectedDate)).toList()
      ..sort((a,b) => a.start.compareTo(b.start));
    return PageBody(title: hotels[hotelIndex], subtitle: 'Calendario mensual y personas asignadas a cada turno.',
      action: Wrap(spacing: 8, children: [
        OutlinedButton.icon(onPressed: () => setState(() => selectedHotel = null),
            icon: const Icon(Icons.arrow_back), label: const Text('Hoteles')),
        FilledButton.icon(onPressed: () => showAddShift(context, widget.store, hotelId: hotelIndex, initialDate: selectedDate),
            icon: const Icon(Icons.add), label: const Text('Nuevo turno')),
      ]),
      children: [
        Panel(child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconButton(onPressed: () => setState(() => visibleMonth = DateTime(visibleMonth.year, visibleMonth.month - 1)), icon: const Icon(Icons.chevron_left)),
            Text('${monthName(visibleMonth.month)} ${visibleMonth.year}', style: const TextStyle(fontSize: 18, color: navy, fontWeight: FontWeight.w800)),
            IconButton(onPressed: () => setState(() => visibleMonth = DateTime(visibleMonth.year, visibleMonth.month + 1)), icon: const Icon(Icons.chevron_right)),
          ]),
          const SizedBox(height: 12),
          Row(children: [for (final day in const ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
            Expanded(child: Center(child: Text(day, style: const TextStyle(color: muted, fontWeight: FontWeight.w700))))]),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, bounds) {
            final first = DateTime(visibleMonth.year, visibleMonth.month, 1);
            final pad = first.weekday - 1;
            final days = DateTime(visibleMonth.year, visibleMonth.month + 1, 0).day;
            final cells = ((pad + days + 6) ~/ 7) * 7;
            final cellWidth = bounds.maxWidth / 7;
            return Wrap(children: List.generate(cells, (index) {
              final dayNumber = index - pad + 1;
              if (dayNumber < 1 || dayNumber > days) return SizedBox(width: cellWidth, height: 74);
              final dayDate = DateTime(visibleMonth.year, visibleMonth.month, dayNumber);
              final dayShifts = widget.store.shifts.where((s) => s.hotelId == hotelIndex && DateUtils.isSameDay(s.day, dayDate)).toList();
              final active = DateUtils.isSameDay(selectedDate, dayDate);
              return SizedBox(width: cellWidth, height: 74,
                child: Padding(padding: const EdgeInsets.all(2), child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => selectedDate = dayDate),
                  child: Container(padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: active ? purple.withValues(alpha: .17) : cream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: active ? purple : const Color(0xFFECEAE7))),
                    child: Column(children: [
                      Text('$dayNumber', style: TextStyle(fontWeight: FontWeight.w800, color: active ? purple : navy)),
                      if (dayShifts.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('${dayShifts.length} turno${dayShifts.length == 1 ? '' : 's'}',
                          maxLines: 1, style: const TextStyle(fontSize: 9, color: purple, fontWeight: FontWeight.w700)),
                        SizedBox(height: 15, child: Row(mainAxisAlignment: MainAxisAlignment.center,
                          children: dayShifts.take(3).map((s) => Padding(padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: EmployeeAvatar(employee: widget.store.employee(s.employeeId), radius: 7))).toList())),
                      ],
                    ])),
                )));
            }));
          }),
        ])),
        Text('Turnos del ${dateLabel(selectedDate)}', style: const TextStyle(fontSize: 19, color: navy, fontWeight: FontWeight.w800)),
        if (selectedShifts.isEmpty) const Panel(child: Text('No hay empleados asignados este día en este hotel.')),
        ...selectedShifts.map((s) => ShiftCard(shift: s, store: widget.store)),
        const Panel(child: Text('RN01: sin solapamientos · RN02: 12 h de descanso · RN03: advertencias por jornada', style: TextStyle(color: muted, fontSize: 12))),
      ]);
  }
}

String monthName(int month) => const [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'][month - 1];

class ShiftCard extends StatelessWidget {
  const ShiftCard({super.key, required this.shift, required this.store});
  final Shift shift;
  final DemoStore store;
  @override
  Widget build(BuildContext context) => Panel(child: Row(children: [
    EmployeeAvatar(employee: store.employee(shift.employeeId)),
    const SizedBox(width: 14),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(store.employeeName(shift.employeeId), style: const TextStyle(fontWeight: FontWeight.w800, color: navy)),
      const SizedBox(height: 4), Text('${dateLabel(shift.day)} · ${shift.department}', style: const TextStyle(color: muted)),
    ])),
    TinyTag('${hourLabel(shift.start)}–${hourLabel(shift.end)}'),
  ]));
}

Future<void> showAddShift(BuildContext context, DemoStore store, {required int hotelId, DateTime? initialDate}) async {
  final hotelEmployees = store.employees.where((e) => e.hotelId == hotelId).toList();
  if (hotelEmployees.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Este hotel todavía no tiene empleados asignados.')));
    return;
  }
  int employeeId = hotelEmployees.first.id;
  DateTime date = initialDate ?? DateUtils.dateOnly(DateTime.now());
  int start = 8, end = 16;
  await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
    title: const Text('Asignar nuevo turno'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<int>(initialValue: employeeId,
        decoration: const InputDecoration(labelText: 'Empleado'),
        items: hotelEmployees.map((e) => DropdownMenuItem(value: e.id, child: Text(e.name))).toList(),
        onChanged: (v) => refresh(() => employeeId = v!)),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: () async {
        final picked = await showDatePicker(context: context, initialDate: date,
          firstDate: DateTime.now().subtract(const Duration(days: 30)), lastDate: DateTime.now().add(const Duration(days: 365)));
        if (picked != null) refresh(() => date = picked);
      }, icon: const Icon(Icons.calendar_today), label: Text(dateLabel(date))),
      const SizedBox(height: 14),
      DropdownButtonFormField<int>(initialValue: start, decoration: const InputDecoration(labelText: 'Hora de inicio'),
        items: List.generate(24, (i) => DropdownMenuItem(value: i, child: Text(hourLabel(i)))),
        onChanged: (v) => refresh(() => start = v!)),
      const SizedBox(height: 14),
      DropdownButtonFormField<int>(initialValue: end, decoration: const InputDecoration(labelText: 'Hora de fin'),
        items: List.generate(24, (i) => DropdownMenuItem(value: i, child: Text(hourLabel(i)))),
        onChanged: (v) => refresh(() => end = v!)),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      
FilledButton(
  onPressed: () async {
    final messenger = ScaffoldMessenger.of(context);

    // 1. Validación con los turnos locales.
    final validacionLocal = store.comprobarNuevoTurno(
      employeeId,
      date,
      start,
      end,
    );

    if (validacionLocal.state == 'BLOQUEADA') {
      messenger.showSnackBar(
        SnackBar(content: Text(validacionLocal.message)),
      );
      return;
    }

    // 2. Identificar al empleado y su hotel.
    final empleado = store.employee(employeeId);
    final empleadoFirebaseId = empleado.firebaseId;

    final hotelFirebaseId =
        store.obtenerFirebaseIdHotel(empleado.hotelId);

    if (empleadoFirebaseId == null ||
        hotelFirebaseId == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No se ha encontrado el empleado o el hotel en Firebase.',
          ),
        ),
      );
      return;
    }

    try {
      final servicio = TurnoService();

      // 3. Consultar conflictos existentes en Firebase.
      final validacionFirebase =
          await servicio.validarTurnoFirebase(
        empleadoId: empleadoFirebaseId,
        fecha: date,
        horaInicio: start,
        horaFin: end,
        horasContratadas: empleado.weeklyHours,
      );

      if (!context.mounted) return;

      if (validacionFirebase.startsWith('BLOQUEADA')) {
        messenger.showSnackBar(
          SnackBar(content: Text(validacionFirebase)),
        );
        return;
      }

      // 4. Guardar en Firebase.
      await servicio.crearTurno(
        empleadoId: empleadoFirebaseId,
        hotelId: hotelFirebaseId,
        departamento: empleado.department,
        fecha: date,
        horaInicio: start,
        horaFin: end,
      );

      if (!context.mounted) return;

      // La sincronización existente incorporará
      // el turno desde Firebase al calendario local.
      Navigator.pop(context);

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            validacionFirebase.startsWith('ADVERTENCIA')
                ? 'Turno guardado. $validacionFirebase'
                : 'Turno guardado correctamente en Firebase.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text('Error al guardar el turno: $e'),
        ),
      );
    }
  },
  child: const Text('Validar y guardar'),
),
],
  )));
}

class AvatarEmpleadoFirebase extends StatelessWidget {
  const AvatarEmpleadoFirebase({
    super.key,
    required this.empleadoId,
  });

  final String empleadoId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('fotosPerfil')
          .doc(empleadoId)
          .snapshots(),
      builder: (context, snapshot) {
        Uint8List? foto;

        final datos = snapshot.data?.data();
        final fotoBase64 = datos?['fotoBase64'];

        if (fotoBase64 is String && fotoBase64.isNotEmpty) {
          try {
            foto = base64Decode(fotoBase64);
          } catch (_) {
            foto = null;
          }
        }

        return CircleAvatar(
          radius: 30,
          backgroundColor: const Color(0xFFEDE8F8),
          backgroundImage: foto != null
              ? MemoryImage(foto)
              : null,
          child: foto == null
              ? const Icon(
                  Icons.person_rounded,
                  color: purple,
                  size: 30,
                )
              : null,
        );
      },
    );
  }
}


class TeamPage extends StatelessWidget {
  const TeamPage({
    super.key,
    required this.store,
    required this.isManager,
    required this.employeeId,
  });

  final DemoStore store;
  final bool isManager;
  final int? employeeId;

  @override
  Widget build(BuildContext context) {
    // El empleado conserva su perfil local y el botón de fotografía.
    if (!isManager) {
      final visible = store.employees
          .where((e) => e.id == employeeId)
          .toList();

      return PageBody(
        title: 'Mi perfil',
        subtitle: 'Puedes subir o cambiar tu foto de perfil.',
        children: [
          ...visible.map(
            (e) => Panel(
              child: Row(
                children: [
                  EmployeeAvatar(employee: e, radius: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                        Text(
                          '${e.department} · ${hotels[e.hotelId]}',
                          style: const TextStyle(color: muted),
                        ),
                        const SizedBox(height: 5),
                        TinyTag('${e.weeklyHours} h/sem'),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Elegir foto de perfil',
                    icon: const Icon(
                      Icons.add_a_photo_outlined,
                      color: purple,
                    ),
                    onPressed: () async {
                      final error =
                          await store.pickEmployeePhoto(e.id);

                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              error ??
                                  'Foto actualizada en este dispositivo.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // El responsable consulta los empleados de Firebase.
    return StreamBuilder<List<EmpleadoFirebase>>(
      stream: EmpleadoService().obtenerEmpleados(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return PageBody(
            title: 'Nuestro equipo',
            subtitle: 'No se han podido cargar los empleados.',
            children: [
              Panel(
                child: Text(
                  'Error de Firebase: ${snapshot.error}',
                  style: const TextStyle(color: muted),
                ),
              ),
            ],
          );
        }

        if (!snapshot.hasData) {
          return PageBody(
            title: 'Nuestro equipo',
            subtitle: 'Cargando empleados desde Firebase...',
            children: const [
              Center(child: CircularProgressIndicator()),
            ],
          );
        }

        final empleados = [...snapshot.data!]
          ..sort((a, b) => a.nombre.compareTo(b.nombre));

        
return PageBody(
  title: 'Nuestro equipo',
  subtitle: 'Empleados activos registrados en Firebase.',
  action: ElevatedButton.icon(
    onPressed: () {
  final nombreController = TextEditingController();
  final correoController = TextEditingController();
  final departamentoController = TextEditingController();
  String? hotelSeleccionado;
  final horasController = TextEditingController();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Añadir empleado'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
  controller: nombreController,
  decoration: InputDecoration(
    labelText: 'Nombre y apellidos',
    prefixIcon: Icon(Icons.person_outline),
  ),
),
            SizedBox(height: 14),

TextField(
  controller: correoController,
  keyboardType: TextInputType.emailAddress,
  textCapitalization: TextCapitalization.none,
  autocorrect: false,
  decoration: InputDecoration(
    labelText: 'Correo electrónico',
    hintText: 'empleado@ejemplo.com',
    prefixIcon: Icon(Icons.email_outlined),
  ),
),
SizedBox(height: 14),

            TextField(
  controller: departamentoController,
  textCapitalization: TextCapitalization.words,
  decoration: const InputDecoration(
    labelText: 'Departamento',
    prefixIcon: Icon(Icons.work_outline),
  ),
),
            
DropdownButtonFormField<String>(
  decoration: const InputDecoration(
    labelText: 'Hotel',
    prefixIcon: Icon(Icons.apartment_outlined),
  ),
  hint: const Text('Selecciona un hotel'),
  items: const [
    DropdownMenuItem(
      value: 'centro',
      child: Text('Centro'),
    ),
    DropdownMenuItem(
      value: 'jardines',
      child: Text('Jardines'),
    ),
    DropdownMenuItem(
      value: 'mirador',
      child: Text('Mirador'),
    ),
  ],
 onChanged: (value) {
  hotelSeleccionado = value;
},
),

            SizedBox(height: 14),
            
TextField(
  controller: horasController,
  keyboardType: TextInputType.number,
  decoration: const InputDecoration(
    labelText: 'Horas semanales',
    prefixIcon: Icon(Icons.schedule),
    hintText: 'Ejemplo: 25',
  ),
),

          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        
ElevatedButton(
  onPressed: () async{
    final nombre = nombreController.text.trim();
    final correo = correoController.text.trim();
    final departamento = departamentoController.text.trim();
    final horas = int.tryParse(horasController.text.trim());

    final correoValido = RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    ).hasMatch(correo);

    String? error;

    if (nombre.isEmpty) {
      error = 'Introduce el nombre y los apellidos.';
    } else if (!correoValido) {
      error = 'Introduce un correo electrónico válido.';
    } else if (departamento.isEmpty) {
      error = 'Introduce el departamento.';
    } else if (hotelSeleccionado == null) {
      error = 'Selecciona un hotel.';
    } else if (horas == null || horas < 1 || horas > 40) {
      error = 'Introduce una jornada entre 1 y 40 horas.';
    }

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }

    
try {
  await EmpleadoService().crearEmpleado(
    nombre: nombre,
    correo: correo,
    departamento: departamento,
    hotelId: hotelSeleccionado!,
    horasSemanales: horas!,
  );

  if (!context.mounted) return;

  Navigator.pop(context);

  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Empleado registrado correctamente en Firebase.'),
    ),
  );
} catch (e) {
  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('No se pudo guardar el empleado: $e'),
    ),
  );
}

  },
  child: const Text('Guardar empleado'),
),

      ],
    ),
  );
},
    icon: const Icon(Icons.person_add_alt_1_rounded),
    label: const Text('Añadir empleado'),
  ),
  children: [


            for (var h = 0; h < hotels.length; h++)
              Panel(
                child: Row(
                  children: [
                    const Icon(
                      Icons.apartment_rounded,
                      color: purple,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        hotels[h],
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            for (final e in empleados)
              Panel(
                child: Row(
                  children: [
                    AvatarEmpleadoFirebase(
  empleadoId: e.id,
),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.nombre,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: navy,
                            ),
                          ),
                          Text(
                            '${e.departamento} · ${hotels[
                              e.hotelId == 'centro'
                                  ? 0
                                  : e.hotelId == 'jardines'
                                      ? 1
                                      : 2
                            ]}',
                            style: const TextStyle(color: muted),
                          ),
                          const SizedBox(height: 5),
                          TinyTag('${e.horasSemanales} h/sem'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            if (empleados.isEmpty)
              const Panel(
                child: Text(
                  'Todavía no hay empleados activos.',
                  style: TextStyle(color: muted),
                ),
              ),

            const Panel(
              child: Text(
                'Los empleados se cargan desde Firebase. '
                'Las fotografías y los turnos locales se '
                'vincularán a estas fichas en los próximos pasos.',
                style: TextStyle(color: muted),
              ),
            ),
          ],
        );
      },
    );
  }
}

class AbsencesPage extends StatelessWidget {
  const AbsencesPage({super.key, required this.store, required this.isManager, required this.employeeId});
  final DemoStore store;
  final bool isManager;
  final int? employeeId;
  
@override
Widget build(BuildContext context) {
  return PageBody(
    title: 'Ausencias',
    subtitle: 'Comunicación y seguimiento de ausencias.',
    action: const SizedBox.shrink(),
    children: [
      // Ausencias almacenadas localmente.
      if (store.absences.isEmpty)
        const Panel(
          child: Text('Todavía no hay ausencias comunicadas.'),
        ),

      ...store.absences
          .where((a) => isManager || a.employeeId == employeeId)
          .map(
            (a) => Panel(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: cream,
                  child: Icon(
                    Icons.event_busy_outlined,
                    color: purple,
                  ),
                ),
                title: Text(store.employeeName(a.employeeId)),
                subtitle: Text(
                  '${dateLabel(a.day)} · ${a.reason}',
                ),
                trailing: const TinyTag('Registrada'),
              ),
            ),
          ),

      // Solicitudes recibidas desde Firebase.
      if (isManager)
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('solicitudesAusencia')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Panel(
                child: Text(
                  'Error al cargar las solicitudes de Firebase.',
                ),
              );
            }

            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final solicitudes = snapshot.data!.docs;

            if (solicitudes.isEmpty) {
              return const Panel(
                child: Text(
                  'No hay nuevas ausencias en Firebase.',
                ),
              );
            }

            return Column(
              children: solicitudes.map((documento) {
                final datos = documento.data();

                final empleadoFirebaseId =
                    datos['empleadoId'] as String? ?? '';

                String nombre = 'Empleado';

                for (final empleado in store.employees) {
                  if (empleado.firebaseId == empleadoFirebaseId) {
                    nombre = empleado.name;
                    break;
                  }
                }

                final fecha =
                    datos['fecha'] as String? ?? '';

                final motivo =
                    datos['motivo'] as String? ?? '';

                final estado =
                    datos['estado'] as String? ?? 'pendiente';

                return Panel(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: cream,
                      child: Icon(
                        Icons.event_busy_outlined,
                        color: purple,
                      ),
                    ),
                    title: Text(nombre),
                    subtitle: Text('$fecha · $motivo'),
                    
trailing: estado == 'pendiente'
    ? FilledButton.icon(
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('Marcar como revisada'),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);

          try {
            await FirebaseFirestore.instance
                .collection('solicitudesAusencia')
                .doc(documento.id)
                .update({
              'estado': 'revisada',
            });

            if (!context.mounted) return;

            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'Ausencia marcada como revisada.',
                ),
              ),
            );
          } catch (e) {
            if (!context.mounted) return;

            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'No se pudo actualizar la ausencia: $e',
                ),
              ),
            );
          }
        },
      )
    : const TinyTag('Revisada'),

                  ),
                );
              }).toList(),
            );
          },
        ),
    ],
  );
}

Future<void> showAbsenceDialog(BuildContext context, DemoStore store, bool isManager, int? currentEmployeeId) async {
  int employeeId = isManager ? store.employees.first.id : currentEmployeeId!;
  DateTime date = DateUtils.dateOnly(DateTime.now());
  String reason = 'Asuntos personales';
  await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
    title: const Text('Comunicar ausencia'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      if (isManager) DropdownButtonFormField<int>(initialValue: employeeId,
        decoration: const InputDecoration(labelText: 'Empleado'),
        items: store.employees.map((e) => DropdownMenuItem(value: e.id, child: Text(e.name))).toList(),
        onChanged: (v) => refresh(() => employeeId = v!)),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: () async {
        final value = await showDatePicker(context: context, initialDate: date,
          firstDate: DateTime.now().subtract(const Duration(days: 30)), lastDate: DateTime.now().add(const Duration(days: 365)));
        if (value != null) refresh(() => date = value);
      }, icon: const Icon(Icons.calendar_today), label: Text(dateLabel(date))),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(initialValue: reason,
        decoration: const InputDecoration(labelText: 'Motivo'),
        items: ['Asuntos personales', 'Enfermedad', 'Cita médica', 'Examen', 'Otros']
          .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) => refresh(() => reason = v!)),
    ]),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: () {store.addAbsence(employeeId, date, reason); Navigator.pop(context);},
        child: const Text('Registrar'))],
  ))); // Cierra AlertDialog, StatefulBuilder y showDialog.
}
} // Cierra AbsencesPage.


class SwapsPage extends StatelessWidget {
  const SwapsPage({
    super.key,
    required this.store,
    required this.isManager,
    required this.employeeId,
  });

  final DemoStore store;
  final bool isManager;
  final int? employeeId;

  String nombreEmpleadoFirebase(String firebaseId) {
    for (final empleado in store.employees) {
      if (empleado.firebaseId == firebaseId) {
        return empleado.name;
      }
    }
    return 'Empleado';
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'Intercambios',
      subtitle: 'Solicitudes de cambio de turno entre empleados.',
      action: FilledButton.icon(
        onPressed: () => showSwapDialog(
          context,
          store,
          isManager,
          employeeId,
        ),
        icon: const Icon(Icons.add),
        label: const Text('Solicitar'),
      ),
      children: [
        // Intercambios locales anteriores.
        ...store.swaps
            .where(
              (s) =>
                  isManager ||
                  s.fromId == employeeId ||
                  s.toId == employeeId,
            )
            .map(
              (swap) => Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${store.employeeName(swap.fromId)} → '
                      '${store.employeeName(swap.toId)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Turno #${swap.shiftId}'),
                    const SizedBox(height: 12),
                    if (swap.approved)
                      const TinyTag(
                        'Aprobada',
                        color: Colors.green,
                      )
                    else if (swap.rejected)
                      const TinyTag(
                        'Rechazada',
                        color: Colors.red,
                      )
                    else if (isManager)
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => store.rejectSwap(swap),
                            child: const Text('Rechazar'),
                          ),
                          FilledButton(
                            onPressed: () {
                              final resultado =
                                  store.approveSwap(swap);

                              ScaffoldMessenger.of(context)
                                  .showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${resultado.state}: '
                                    '${resultado.message}',
                                  ),
                                ),
                              );
                            },
                            child: const Text('Validar y aprobar'),
                          ),
                        ],
                      )
                    else
                      const TinyTag('Pendiente'),
                  ],
                ),
              ),
            ),

        // Solicitudes reales recibidas desde Firebase.
        if (isManager)
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('solicitudesIntercambio')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Panel(
                  child: Text(
                    'No se pudieron cargar los intercambios.',
                  ),
                );
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final solicitudes = snapshot.data!.docs;

              if (solicitudes.isEmpty) {
                return const Panel(
                  child: Text(
                    'No hay nuevas solicitudes de intercambio.',
                  ),
                );
              }

              return Column(
                children: solicitudes.map((documento) {
                  final datos = documento.data();

                  final origen =
                      datos['empleadoId'] as String? ?? '';

                  final destino =
                      datos['destinatarioId'] as String? ?? '';

                  final turnoId =
                      datos['turnoId'] as String? ?? '';

                  final estado =
                      datos['estado'] as String? ?? 'pendiente';

                  return Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.swap_horiz,
                              color: purple,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${nombreEmpleadoFirebase(origen)} → '
                                '${nombreEmpleadoFirebase(destino)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: navy,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Turno: $turnoId',
                          style: const TextStyle(color: muted),
                        ),
                        const SizedBox(height: 12),
                        
if (estado == 'pendiente')
  Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const TinyTag('Pendiente de validación'),
      const SizedBox(width: 16),

FilledButton.icon(
  icon: const Icon(Icons.fact_check_outlined, size: 18),
  label: const Text('Validar cambio'),
  onPressed: () async {
    final messenger = ScaffoldMessenger.of(context);

    final servicio = TurnoService();

    final resultado = await servicio.validarCesionTurno(
      turnoId: turnoId,
      empleadoOrigenId: origen,
      empleadoDestinoId: destino,
    );

    if (!context.mounted) return;

    final bloqueada = resultado.startsWith('BLOQUEADA') ||
        resultado.startsWith('ERROR');

    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(resultado),
        backgroundColor: bloqueada
            ? Colors.red.shade700
            : resultado.startsWith('ADVERTENCIA')
                ? Colors.orange.shade700
                : Colors.green.shade700,
      ),
    );
  },
),
const SizedBox(width: 8),

FilledButton.icon(
  icon: const Icon(
    Icons.check_circle_outline,
    size: 18,
  ),
  label: const Text('Aprobar cesión'),
  onPressed: () async {
    final messenger = ScaffoldMessenger.of(context);

    final resultado = await TurnoService().aprobarCesionTurno(
      solicitudId: documento.id,
    );

    if (!context.mounted) return;

    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(resultado),
        backgroundColor: resultado.startsWith('APROBADA')
            ? Colors.green.shade700
            : Colors.red.shade700,
      ),
    );
  },
),

const SizedBox(width: 8),


      OutlinedButton.icon(
        icon: const Icon(Icons.close, size: 18),
        label: const Text('Rechazar'),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);

          try {
            await FirebaseFirestore.instance
                .collection('solicitudesIntercambio')
                .doc(documento.id)
                .update({
              'estado': 'rechazada',
            });

            if (!context.mounted) return;

            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'Solicitud de intercambio rechazada.',
                ),
              ),
            );
          } catch (e) {
            if (!context.mounted) return;

            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'No se pudo rechazar la solicitud: $e',
                ),
              ),
            );
          }
        },
      ),
    ],
  )

else if (estado == 'aprobada')
  const TinyTag(
    'Aprobada',
    color: Colors.green,
  )
else if (estado == 'rechazada')
  const TinyTag(
    'Rechazada',
    color: Colors.red,
  )
else
  TinyTag(
    'Estado: $estado',
  ),


                        
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
      ],
    );
  }
}


Future<void> showSwapDialog(BuildContext context, DemoStore store, bool isManager, int? currentEmployeeId) async {
  if (store.shifts.isEmpty) return;
  int shiftId = isManager ? store.shifts.first.id :
      store.shifts.firstWhere((s) => s.employeeId == currentEmployeeId, orElse: () => store.shifts.first).id;
  int toId = 2;
  final allowed = isManager ? store.shifts : store.shifts.where((s) => s.employeeId == currentEmployeeId).toList();
  if (allowed.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No tienes turnos para intercambiar.')));
    return;
  }
  shiftId = allowed.first.id;
  await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
    title: const Text('Solicitar intercambio'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<int>(initialValue: shiftId,
        decoration: const InputDecoration(labelText: 'Turno a intercambiar'),
        isExpanded: true,
        items: allowed.map((s) => DropdownMenuItem(value: s.id,
          child: Text('${dateLabel(s.day)} · ${store.employeeName(s.employeeId)}', overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) => refresh(() => shiftId = v!)),
      const SizedBox(height: 14),
      DropdownButtonFormField<int>(initialValue: toId,
        decoration: const InputDecoration(labelText: 'Empleado propuesto'),
        items: store.employees.map((e) => DropdownMenuItem(value: e.id, child: Text(e.name))).toList(),
        onChanged: (v) => refresh(() => toId = v!)),
    ]),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: () {
        final shift = allowed.firstWhere((s) => s.id == shiftId);
        if (shift.employeeId == toId) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Elige otro empleado.')));
          return;
        }
        store.requestSwap(shift.employeeId, toId, shiftId);
        Navigator.pop(context);
      }, child: const Text('Enviar solicitud'))],
  )));
}
