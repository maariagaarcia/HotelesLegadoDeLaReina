
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class CalendarioEmpleado extends StatefulWidget {
  const CalendarioEmpleado({
    super.key,
    required this.turnos,
  });

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> turnos;

  @override
  State<CalendarioEmpleado> createState() =>
      _CalendarioEmpleadoState();
}

class _CalendarioEmpleadoState extends State<CalendarioEmpleado> {
  late DateTime lunes;

  @override
  void initState() {
    super.initState();
    lunes = inicioSemana(DateTime.now());
  }

  DateTime inicioSemana(DateTime fecha) {
    final dia = DateTime(fecha.year, fecha.month, fecha.day);
    return dia.subtract(Duration(days: dia.weekday - 1));
  }

  String fechaFirebase(DateTime fecha) {
    return '${fecha.year.toString().padLeft(4, '0')}-'
        '${fecha.month.toString().padLeft(2, '0')}-'
        '${fecha.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    const horaInicial = 0;
    const horaFinal = 24;
    const altoHora = 48.0;
    const anchoHoras = 55.0;

    final dias = List.generate(
      7,
      (i) => lunes.add(Duration(days: i)),
    );

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () {
                setState(() {
                  lunes = lunes.subtract(const Duration(days: 7));
                });
              },
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${dias.first.day}/${dias.first.month} - '
                '${dias.last.day}/${dias.last.month}/${dias.last.year}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              onPressed: () {
                setState(() {
                  lunes = lunes.add(const Duration(days: 7));
                });
              },
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const SizedBox(width: anchoHoras),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Text(
                  '${['L', 'M', 'X', 'J', 'V', 'S', 'D'][i]}\n'
                  '${dias[i].day}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 550,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final anchoDia =
                  (constraints.maxWidth - anchoHoras) / 7;

              return SingleChildScrollView(
                child: SizedBox(
                  height: (horaFinal - horaInicial) * altoHora,
                  child: Stack(
                    children: [
                      for (int hora = horaInicial;
                          hora <= horaFinal;
                          hora++)
                        Positioned(
                          top: hora * altoHora,
                          left: 0,
                          right: 0,
                          child: Row(
                            children: [
                              SizedBox(
                                width: anchoHoras,
                                child: Text(
                                  '${hora.toString().padLeft(2, '0')}:00',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                              const Expanded(
                                child: Divider(height: 1),
                              ),
                            ],
                          ),
                        ),
                      for (var i = 0; i <= 7; i++)
                        Positioned(
                          top: 0,
                          bottom: 0,
                          left: anchoHoras + (i * anchoDia),
                          child: Container(
                            width: 1,
                            color: Colors.black12,
                          ),
                        ),
                      for (final turno in widget.turnos)
                        if (dias.any(
                          (dia) =>
                              fechaFirebase(dia) ==
                              turno.data()['fecha'],
                        ))
                          Builder(
                            builder: (context) {
                              final datos = turno.data();

                              final indice = dias.indexWhere(
                                (dia) =>
                                    fechaFirebase(dia) ==
                                    datos['fecha'],
                              );

                              final inicio =
                                  (datos['horaInicio'] as num).toDouble();
                              final fin =
                                  (datos['horaFin'] as num).toDouble();

                              return Positioned(
                                left: anchoHoras +
                                    indice * anchoDia +
                                    2,
                                top: inicio * altoHora + 1,
                                width: anchoDia - 4,
                                height: (fin - inicio) * altoHora - 2,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6860A8),
                                    borderRadius:
                                        BorderRadius.circular(8),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${inicio.toInt().toString().padLeft(2, '0')}:00',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        datos['departamento'] ?? '',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${fin.toInt().toString().padLeft(2, '0')}:00',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
