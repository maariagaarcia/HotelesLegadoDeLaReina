
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AusenciasEmpleado extends StatefulWidget {
  const AusenciasEmpleado({
    super.key,
    required this.empleadoId,
  });

  final String empleadoId;

  @override
  State<AusenciasEmpleado> createState() =>
      _AusenciasEmpleadoState();
}

class _AusenciasEmpleadoState extends State<AusenciasEmpleado> {
  DateTime fecha = DateUtils.dateOnly(DateTime.now());
  String motivo = 'Enfermedad';
  bool guardando = false;

  final motivos = [
    'Enfermedad',
    'Cita médica',
    'Asuntos personales',
    'Examen',
    'Otros',
  ];

  String fechaFirebase(DateTime dia) {
    return '${dia.year.toString().padLeft(4, '0')}-'
        '${dia.month.toString().padLeft(2, '0')}-'
        '${dia.day.toString().padLeft(2, '0')}';
  }

  Future<void> comunicarAusencia() async {
    final usuario = FirebaseAuth.instance.currentUser;

    if (usuario == null || guardando) return;

    setState(() => guardando = true);

    try {
      await FirebaseFirestore.instance
          .collection('solicitudesAusencia')
          .add({
        'empleadoId': widget.empleadoId,
        'fecha': fechaFirebase(fecha),
        'motivo': motivo,
        'estado': 'pendiente',
        'creadoPor': usuario.uid,
        'fechaCreacion': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ausencia comunicada correctamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo comunicar la ausencia: $e',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => guardando = false);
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
              'Comunicar ausencia',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: Color(0xFF24354F),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Informa a tu responsable si no puedes '
              'acudir a tu turno.',
            ),
            const SizedBox(height: 20),

            OutlinedButton.icon(
              onPressed: guardando
                  ? null
                  : () async {
                      final seleccion = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime(2026),
                        lastDate: DateTime(2030),
                      );

                      if (seleccion != null) {
                        setState(() => fecha = seleccion);
                      }
                    },
              icon: const Icon(Icons.calendar_today),
              label: Text(
                'Fecha: ${fecha.day}/${fecha.month}/${fecha.year}',
              ),
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: motivo,
              decoration: const InputDecoration(
                labelText: 'Motivo de la ausencia',
              ),
              items: motivos
                  .map(
                    (m) => DropdownMenuItem(
                      value: m,
                      child: Text(m),
                    ),
                  )
                  .toList(),
              onChanged: guardando
                  ? null
                  : (valor) {
                      if (valor != null) {
                        setState(() => motivo = valor);
                      }
                    },
            ),

            const SizedBox(height: 20),

            FilledButton.icon(
              onPressed:
                  guardando ? null : comunicarAusencia,
              icon: guardando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.send_outlined),
              label: Text(
                guardando
                    ? 'Enviando...'
                    : 'Comunicar ausencia',
              ),
            ),

const SizedBox(height: 24),

const Text(
  'Mis ausencias comunicadas',
  style: TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
    color: Color(0xFF24354F),
  ),
),

const SizedBox(height: 12),

StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
  stream: FirebaseFirestore.instance
      .collection('solicitudesAusencia')
      .where('empleadoId', isEqualTo: widget.empleadoId)
      .snapshots(),
  builder: (context, snapshot) {
    if (snapshot.hasError) {
      return const Text('No se pudieron cargar las ausencias.');
    }

    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }

    final solicitudes = snapshot.data!.docs.toList();

    solicitudes.sort((a, b) {
      final fechaA = a.data()['fecha'] as String? ?? '';
      final fechaB = b.data()['fecha'] as String? ?? '';
      return fechaB.compareTo(fechaA);
    });

    if (solicitudes.isEmpty) {
      return const Text('Todavía no has comunicado ninguna ausencia.');
    }

    return Column(
      children: solicitudes.map((documento) {
        final datos = documento.data();
        final fecha = datos['fecha'] as String? ?? '';
        final motivo = datos['motivo'] as String? ?? '';
        final estado = datos['estado'] as String? ?? 'pendiente';

        return ListTile(
          leading: const Icon(Icons.event_busy_outlined),
          title: Text(fecha),
          subtitle: Text(motivo),
          trailing: Chip(
            label: Text(
              estado == 'revisada' ? 'Revisada' : 'Pendiente',
            ),
          ),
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
