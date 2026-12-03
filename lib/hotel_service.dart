
import 'package:cloud_firestore/cloud_firestore.dart';

class Hotel {
  final String id;
  final String nombre;
  final String codigo;

  const Hotel({
    required this.id,
    required this.nombre,
    required this.codigo,
  });
}

class HotelService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<Hotel>> obtenerHoteles() {
    return _db
        .collection('hoteles')
        .where('activo', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final datos = doc.data();

        return Hotel(
          id: doc.id,
          nombre: datos['nombre'] as String? ?? '',
          codigo: datos['codigo'] as String? ?? '',
        );
      }).toList();
    });
  }
}
