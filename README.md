# Hoteles Legado de la Reina · app Flutter

Prototipo académico **nativo multiplataforma** (Android, iOS, macOS, Windows, Linux). NO es un sitio web ni necesita un navegador para utilizarse una vez compilado.

## Vista y funcionamiento
- Diseño nuevo (marfil, azul pizarra y lavanda), con diseño adaptado a pantallas pequeñas y grandes.
- **Inicio de sesión obligatorio** y botón de cerrar sesión.
- Dos roles de demostración: responsable y empleado.
- Inicio, cuadrantes, equipo, ausencias, intercambios e historial de actividad.
- Validaciones: RN01 (solapamientos), RN02 (12h), RN03 (advertencia de jornada), comprobación de ausencias.
- No guarda ni transmite datos reales: los datos se reinician al cerrar completamente la app.

## Credenciales de demostración
- Responsable: `responsable@legado.es` / `Demo1234`
- Empleado: `empleado@legado.es` / `Demo1234`

**ATENCIÓN**: esas cuentas son una simulación local codificada en `lib/main.dart`, **no** un sistema de autenticación real. No uses contraseñas ni datos personales auténticos. El modo empleado es una aproximación para la demostración: se necesita backend para permisos verdaderamente seguros.

## Ejecutar en Mac
1. Instala [Flutter](https://docs.flutter.dev/get-started/install) y Xcode (para iOS/macOS) y/o Android Studio (para Android).
2. Extrae esta carpeta, abre Terminal en ella y ejecuta:

```bash
flutter create --platforms=android,ios,macos,windows,linux .
flutter pub get
flutter run -d macos
```

Para un Android conectado o emulador, ejecuta `flutter devices` y `flutter run -d <device-id>`. Para iPhone debes usar un Mac con Xcode, firma de código y un dispositivo/simulador configurado. Windows solo puede compilarse desde Windows.

El comando `flutter create` genera las carpetas de proyecto nativas (`android/`, `ios/`, etc.) que no se incluyen porque dependen de las herramientas y plataformas instaladas. **No es un APK ni IPA ya compilado**.

## Siguiente paso para uso real en hoteles
Incorporar Firebase Authentication o un backend propio, base de datos (p. ej. Firestore/PostgreSQL), permisos validados en servidor, notificaciones push y validación robusta de convenios, ausencias, turnos nocturnos, excepciones legales y privacidad/RGPD.

## Nota de validación
En este entorno no está instalado Flutter/Dart, por lo que no se ha podido compilar ni probar la app sobre dispositivos. El proyecto se entrega como **código fuente** listo para generar sus plataformas mediante Flutter CLI.
