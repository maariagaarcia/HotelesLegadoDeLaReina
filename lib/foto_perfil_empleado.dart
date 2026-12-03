
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;

class FotoPerfilEmpleado extends StatefulWidget {
  const FotoPerfilEmpleado({
    super.key,
    required this.empleadoId,
  });

  final String empleadoId;

  @override
  State<FotoPerfilEmpleado> createState() =>
      _FotoPerfilEmpleadoState();
}

class _FotoPerfilEmpleadoState
    extends State<FotoPerfilEmpleado> {
  bool guardando = false;

  Future<void> cambiarFotografia() async {
    if (guardando) return;

    try {
      
final archivo = await FilePicker.pickFile(
  type: FileType.image,
);

if (archivo == null) return;

final Uint8List bytes = await archivo.readAsBytes();


      if (bytes == null) {
        throw Exception('No se pudo leer la imagen seleccionada.');
      }

      final imagen = img.decodeImage(bytes);

      if (imagen == null) {
        throw Exception('El archivo no contiene una imagen válida.');
      }

      setState(() => guardando = true);

      // Reducimos la fotografía para almacenarla
      // en Firestore sin utilizar Firebase Storage.
      final reducida = img.copyResize(
        imagen,
        width: imagen.width > 240 ? 240 : imagen.width,
      );

      final comprimida = img.encodeJpg(
        reducida,
        quality: 65,
      );

      final fotoBase64 = base64Encode(comprimida);

      if (fotoBase64.length > 150000) {
        throw Exception(
          'La fotografía sigue siendo demasiado grande. '
          'Selecciona otra imagen.',
        );
      }

      await FirebaseFirestore.instance
          .collection('fotosPerfil')
          .doc(widget.empleadoId)
          .set({
        'empleadoId': widget.empleadoId,
        'fotoBase64': fotoBase64,
        'actualizadoEn': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fotografía guardada correctamente.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo guardar la fotografía: $e'),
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
    return Column(
      children: [
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('fotosPerfil')
              .doc(widget.empleadoId)
              .snapshots(),
          builder: (context, snapshot) {
            Uint8List? foto;

            final base64 = snapshot.data?.data()?['fotoBase64'];

            if (base64 is String && base64.isNotEmpty) {
              try {
                foto = base64Decode(base64);
              } catch (_) {
                foto = null;
              }
            }

            return ClipOval(
              child: Container(
                height: 110,
                width: 110,
                color: const Color(0xFFF4F1F8),
                child: foto != null
                    ? Image.memory(
                        foto,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(
                            Icons.person_rounded,
                            size: 60,
                            color: Color(0xFF6860A8),
                          );
                        },
                      )
                    : const Icon(
                        Icons.person_rounded,
                        size: 60,
                        color: Color(0xFF6860A8),
                      ),
              ),
            );
          },
        ),

        const SizedBox(height: 16),

        OutlinedButton.icon(
          onPressed: guardando ? null : cambiarFotografia,
          icon: guardando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_a_photo_outlined),
          label: Text(
            guardando
                ? 'Guardando fotografía...'
                : 'Cambiar fotografía',
          ),
        ),
      ],
    );
  }
}
