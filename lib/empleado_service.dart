
import 'package:cloud_firestore/cloud_firestore.dart';

class EmpleadoFirebase {
  final String id;
  final String nombre;
  final String departamento;
  final String hotelId;
  final int horasSemanales;
  final bool activo;
  final String fotoUrl;

  const EmpleadoFirebase({
    required this.id,
    required this.nombre,
    required this.departamento,
    required this.hotelId,
    required this.horasSemanales,
    required this.activo,
    required this.fotoUrl,
  });
}

class EmpleadoService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;




Future<void> crearEmpleado({
  required String nombre,
  required String correo,
  required String departamento,
  required String hotelId,
  required int horasSemanales,
}) async {
  final nombreLimpio = nombre.trim();
  final correoLimpio = correo.trim().toLowerCase();
  final departamentoLimpio = departamento.trim();

  if (nombreLimpio.isEmpty ||
      departamentoLimpio.isEmpty ||
      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
          .hasMatch(correoLimpio)) {
    throw StateError('Revisa los datos del empleado.');
  }

  if (!['centro', 'jardines', 'mirador']
      .contains(hotelId)) {
    throw StateError('El hotel seleccionado no es válido.');
  }

  if (horasSemanales < 1 || horasSemanales > 40) {
    throw StateError('La jornada debe estar entre 1 y 40 horas.');
  }

  // Creamos las referencias de ambos documentos.
  final empleadoRef = _db.collection('empleados').doc();

  final invitacionRef = _db
      .collection('invitaciones')
      .doc(correoLimpio);

  // Evitar reutilizar una invitación existente.
  

  // Ambas escrituras se guardan juntas.
  final batch = _db.batch();

  batch.set(empleadoRef, {
    'nombre': nombreLimpio,
    'correo': correoLimpio,
    'departamento': departamentoLimpio,
    'hotelId': hotelId,
    'horasSemanales': horasSemanales,
    'activo': true,
    'fotoUrl': '',
    'fechaAlta': FieldValue.serverTimestamp(),
  });

  batch.set(invitacionRef, {
    'correo': correoLimpio,
    'empleadoId': empleadoRef.id,
    'activo': true,
    'uid': '',
  });

  await batch.commit();
}




  Stream<List<EmpleadoFirebase>> obtenerEmpleados() {
    return _db
        .collection('empleados')
        .where('activo', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final datos = doc.data();

        return EmpleadoFirebase(
          id: doc.id,
          nombre: datos['nombre'] as String? ?? '',
          departamento: datos['departamento'] as String? ?? '',
          hotelId: datos['hotelId'] as String? ?? '',
          horasSemanales:
              (datos['horasSemanales'] as num?)?.toInt() ?? 0,
          activo: datos['activo'] as bool? ?? false,
          fotoUrl: datos['fotoUrl'] as String? ?? '',
        );
      }).toList();
    });
  }
}
