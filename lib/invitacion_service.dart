
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class InvitacionService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  

  Future<String?> comprobarInvitacion() async {
    final usuario = FirebaseAuth.instance.currentUser;

    if (usuario == null) {
      return null;
    }

    // Consultar el estado actualizado del correo.
    await usuario.reload();

    final actualizado = FirebaseAuth.instance.currentUser;
    debugPrint(
  'DIAGNÓSTICO 1 - Correo verificado: ${actualizado?.emailVerified}',
);

    if (actualizado == null ||
        !actualizado.emailVerified) {
      return null;
    }

    final correo = actualizado.email?.trim().toLowerCase();

    if (correo == null || correo.isEmpty) {
      return null;
    }

    // Buscar exclusivamente la invitación de ese correo.
    final documento = await _db
        .collection('invitaciones')
        .doc(correo)
        .get();

    if (!documento.exists) {
      return null;
    }

    final datos = documento.data()!;

    if (datos['activo'] != true ||
        datos['correo'] != correo) {
      return null;
    }

    return datos['empleadoId'] as String?;
  }


Future<bool> activarPerfilEmpleado() async {
  final usuario = FirebaseAuth.instance.currentUser;

  if (usuario == null) return false;

  await usuario.reload();

  final actualizado = FirebaseAuth.instance.currentUser;

  if (actualizado == null || !actualizado.emailVerified) {
    return false;
  }

  // Actualizar las credenciales de Firebase.
  await actualizado.getIdToken(true);

  final correo = actualizado.email?.trim().toLowerCase();

  if (correo == null || correo.isEmpty) {
    return false;
  }

  // Comprobar la invitación autorizada.
  final empleadoId = await comprobarInvitacion();
  debugPrint(
  'DIAGNÓSTICO 2 - Invitación encontrada: ${empleadoId != null}',
);

  if (empleadoId == null) return false;

  final invitacionRef = _db
      .collection('invitaciones')
      .doc(correo);

  final invitacion = await invitacionRef.get();

  if (!invitacion.exists) return false;

  final datosInvitacion = invitacion.data()!;

  if (datosInvitacion['activo'] != true ||
      datosInvitacion['empleadoId'] != empleadoId) {
    return false;
  }

  // Si ya está vinculada a otra cuenta,
  // no se permite volver a utilizarla.
  final uidAsignado = datosInvitacion['uid'];

  if (uidAsignado != null && uidAsignado != '') {
    return false;
  }

  // Recuperar la ficha del empleado.
  final fichaRef = _db
      .collection('empleados')
      .doc(empleadoId);

  final ficha = await fichaRef.get();

  if (!ficha.exists) return false;

  final datos = ficha.data()!;
  debugPrint(
  'DIAGNÓSTICO 3 - Ficha activa: ${datos['activo'] == true}',
);

debugPrint(
  'DIAGNÓSTICO 4 - Correo coincide: ${datos['correo'] == correo}',
);

debugPrint(
  'DIAGNÓSTICO 5 - Nombre válido: ${datos['nombre'] is String}',
);

  if (datos['activo'] != true ||
      datos['correo'] != correo ||
      datos['nombre'] is! String) {
    return false;
  }

  // Documento de acceso vinculado al UID.
  final perfilRef = _db
      .collection('usuarios')
      .doc(actualizado.uid);

  final perfil = await perfilRef.get();

  if (perfil.exists) {
    return perfil.data()?['rol'] == 'empleado' &&
        perfil.data()?['activo'] == true &&
        perfil.data()?['empleadoId'] == empleadoId &&
        uidAsignado == actualizado.uid;
  }

  // Ambas escrituras se realizan juntas.
  final batch = _db.batch();

  batch.set(perfilRef, {
    'nombre': datos['nombre'],
    'correo': correo,
    'rol': 'empleado',
    'activo': true,
    'empleadoId': empleadoId,
  });

  batch.update(invitacionRef, {
    'uid': actualizado.uid,
  });

  await batch.commit();

  return true;
}


}
