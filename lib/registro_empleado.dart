
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RegistroEmpleadoPage extends StatefulWidget {
  const RegistroEmpleadoPage({super.key});

  @override
  State<RegistroEmpleadoPage> createState() =>
      _RegistroEmpleadoPageState();
}

class _RegistroEmpleadoPageState
    extends State<RegistroEmpleadoPage> {
  final correoController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmarController = TextEditingController();

  bool ocultarPassword = true;
  bool ocultarConfirmacion = true;

  @override
  void dispose() {
    correoController.dispose();
    passwordController.dispose();
    confirmarController.dispose();
    super.dispose();
  }


Future<void> comprobarFormulario() async {
  final correo = correoController.text.trim().toLowerCase();
  final password = passwordController.text;
  final confirmar = confirmarController.text;

  String? error;

  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
      .hasMatch(correo)) {
    error = 'Introduce un correo electrónico válido.';
  } else if (password.length < 8) {
    error = 'La contraseña debe tener al menos 8 caracteres.';
  } else if (password != confirmar) {
    error = 'Las contraseñas no coinciden.';
  }

  if (error != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error)),
    );
    return;
  }

  try {
    await FirebaseAuth.instance.setLanguageCode('es');

    final resultado = await FirebaseAuth.instance
        .createUserWithEmailAndPassword(
      email: correo,
      password: password,
    );

    await resultado.user!.sendEmailVerification();

    // Registrar la cuenta no da acceso a la aplicación.
    // Cerramos la sesión mientras se verifica el correo.
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Cuenta creada. Revisa tu correo para verificarla. '
          'El acceso todavía está pendiente de autorización.',
        ),
      ),
    );

  } on FirebaseAuthException catch (e) {
    if (!mounted) return;

    final mensaje = switch (e.code) {
      'email-already-in-use' =>
        'Este correo ya tiene una cuenta registrada.',
      'weak-password' =>
        'La contraseña no cumple los requisitos de seguridad.',
      'invalid-email' =>
        'El correo electrónico no es válido.',
      _ => 'No se pudo completar el registro: ${e.code}',
    };

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje)),
    );

  } catch (e) {
    // Si se creó una sesión, no debe permanecer abierta.
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No se pudo completar la operación: $e'),
      ),
    );
  }
}


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crear cuenta de empleado'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.person_add_alt_1_rounded,
                  size: 54,
                  color: Color(0xFF7062AA),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Activa tu cuenta',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Utiliza el correo con el que tu responsable '
                  'te ha dado de alta.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 30),
                TextField(
                  controller: correoController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: ocultarPassword,
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => ocultarPassword = !ocultarPassword,
                      ),
                      icon: Icon(
                        ocultarPassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: confirmarController,
                  obscureText: ocultarConfirmacion,
                  decoration: InputDecoration(
                    labelText: 'Confirmar contraseña',
                    prefixIcon: const Icon(Icons.lock_reset_outlined),
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => ocultarConfirmacion =
                            !ocultarConfirmacion,
                      ),
                      icon: Icon(
                        ocultarConfirmacion
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: comprobarFormulario,
                  child: const Text('Crear mi cuenta'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
