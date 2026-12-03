
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class IntercambiosEmpleado extends StatefulWidget {
  const IntercambiosEmpleado({
    super.key,
    required this.empleadoId,
  });

  final String empleadoId;

  @override
  State<IntercambiosEmpleado> createState() =>
      _IntercambiosEmpleadoState();
}

class _IntercambiosEmpleadoState
    extends State<IntercambiosEmpleado> {
  String? turnoSeleccionado;
  String? destinatarioSeleccionado;
  bool enviando = false;

  // Compañeros disponibles para la demostración.
  // Más adelante obtendremos esta lista de forma segura
  // desde Firebase, filtrando por hotel.
  final companeros = <String, String>{
    '8xjJbgVN3C4pb4FS9X2v': 'Alberto Corroto',
  };

  Future<void> solicitarIntercambio() async {
    final usuario = FirebaseAuth.instance.currentUser;

    if (usuario == null ||
        turnoSeleccionado == null ||
        destinatarioSeleccionado == null ||
        enviando) {
      return;
    }

    setState(() => enviando = true);

    try {
      await FirebaseFirestore.instance
          .collection('solicitudesIntercambio')
          .add({
        'empleadoId': widget.empleadoId,
        'turnoId': turnoSeleccionado,
        'destinatarioId': destinatarioSeleccionado,
        'estado': 'pendiente',
        'creadoPor': usuario.uid,
        'fechaCreacion': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Solicitud de intercambio enviada correctamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al enviar la solicitud: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => enviando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Solicitar intercambio',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: Color(0xFF24354F),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Selecciona uno de tus turnos y el compañero '
              'con el que deseas cambiarlo.',
            ),
            const SizedBox(height: 20),

            StreamBuilder<
                QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('turnos')
                  .where(
                    'empleadoId',
                    isEqualTo: widget.empleadoId,
                  )
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text(
                    'No se pudieron cargar tus turnos.',
                  );
                }

                if (!snapshot.hasData) {
                  return const LinearProgressIndicator();
                }

                final turnos = snapshot.data!.docs
                    .where(
                      (doc) => doc.data()['activo'] == true,
                    )
                    .toList();

                if (turnos.isEmpty) {
                  return const Text(
                    'No tienes turnos disponibles '
                    'para solicitar un intercambio.',
                  );
                }

                final ids = turnos.map((t) => t.id).toSet();
                final seleccionado =
                    ids.contains(turnoSeleccionado)
                        ? turnoSeleccionado
                        : null;

                return DropdownButtonFormField<String>(
                  key: ValueKey(seleccionado),
                  initialValue: seleccionado,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Turno que deseas cambiar',
                  ),
                  items: turnos.map((doc) {
                    final datos = doc.data();
                    final fecha = datos['fecha'] ?? '';
                    final inicio = datos['horaInicio'] ?? '';
                    final fin = datos['horaFin'] ?? '';

                    return DropdownMenuItem(
                      value: doc.id,
                      child: Text(
                        '$fecha · $inicio:00–$fin:00',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: enviando
                      ? null
                      : (valor) {
                          setState(() {
                            turnoSeleccionado = valor;
                          });
                        },
                );
              },
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: destinatarioSeleccionado,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Compañero propuesto',
              ),
              items: companeros.entries.map((entry) {
                return DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value),
                );
              }).toList(),
              onChanged: enviando
                  ? null
                  : (valor) {
                      setState(() {
                        destinatarioSeleccionado = valor;
                      });
                    },
            ),

            const SizedBox(height: 20),

            FilledButton.icon(
              onPressed: enviando ||
                      turnoSeleccionado == null ||
                      destinatarioSeleccionado == null
                  ? null
                  : solicitarIntercambio,
              icon: const Icon(Icons.swap_horiz),
              label: Text(
                enviando
                    ? 'Enviando...'
                    : 'Enviar solicitud',
              ),
            ),

            const SizedBox(height: 24),

            const Text(
              'Mis solicitudes',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            StreamBuilder<
                QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('solicitudesIntercambio')
                  .where(
                    'empleadoId',
                    isEqualTo: widget.empleadoId,
                  )
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text(
                    'No se pudieron cargar las solicitudes.',
                  );
                }

                if (!snapshot.hasData) {
                  return const LinearProgressIndicator();
                }

                final solicitudes = snapshot.data!.docs;

                if (solicitudes.isEmpty) {
                  return const Text(
                    'Todavía no has solicitado intercambios.',
                  );
                }

                return Column(
                  children: solicitudes.map((doc) {
                    final datos = doc.data();

                    final destinatario =
                        datos['destinatarioId'] as String? ?? '';

                    final nombre =
                        companeros[destinatario] ?? 'Compañero';

                    final estado =
                        datos['estado'] as String? ?? 'pendiente';

                    return ListTile(
                      leading: const Icon(Icons.swap_horiz),
                      title: Text('Intercambio con $nombre'),
                      subtitle: Text('Estado: $estado'),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
