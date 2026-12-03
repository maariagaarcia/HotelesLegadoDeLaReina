
const { onCall, HttpsError } =
  require("firebase-functions/v2/https");

const admin = require("firebase-admin");

admin.initializeApp();

const db = admin.firestore();

const HORAS_DESCANSO = 12;

function fechaValida(fecha) {
  if (
    typeof fecha !== "string" ||
    !/^\d{4}-\d{2}-\d{2}$/.test(fecha)
  ) {
    return false;
  }

  const dia = new Date(`${fecha}T00:00:00Z`);

  return (
    !Number.isNaN(dia.getTime()) &&
    dia.toISOString().slice(0, 10) === fecha
  );
}

function obtenerInicioSemana(fecha) {
  const dia = new Date(`${fecha}T00:00:00Z`);

  const diasDesdeLunes = (dia.getUTCDay() + 6) % 7;

  dia.setUTCDate(dia.getUTCDate() - diasDesdeLunes);

  return dia.getTime();
}

exports.crearTurnoSeguro = onCall(
  {
    region: "europe-west1",
    maxInstances: 10,
  },
  async (request) => {
    // 1. Exigir autenticación.
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Debes iniciar sesión."
      );
    }

    const {
      empleadoId,
      fecha,
      horaInicio,
      horaFin,
    } = request.data || {};

    // 2. Validar los datos recibidos.
    if (
      typeof empleadoId !== "string" ||
      !/^[a-zA-Z0-9_-]{1,100}$/.test(empleadoId) ||
      !fechaValida(fecha) ||
      !Number.isInteger(horaInicio) ||
      !Number.isInteger(horaFin) ||
      horaInicio < 0 ||
      horaFin > 24 ||
      horaInicio >= horaFin
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Los datos del turno no son válidos."
      );
    }

    // Identificador estable para evitar duplicados exactos.
    const turnoId =
      `turno_${empleadoId}_${fecha}_${horaInicio}_${horaFin}`;

    const turnoRef = db.collection("turnos").doc(turnoId);
    const empleadoRef = db.collection("empleados").doc(empleadoId);
    const usuarioRef = db
      .collection("usuarios")
      .doc(request.auth.uid);

    // Este documento coordina las escrituras
    // simultáneas sobre el mismo empleado.
    const bloqueoRef = db
      .collection("bloqueosTurnos")
      .doc(empleadoId);

    const resultado = await db.runTransaction(
      async (transaction) => {
        // 3. Todas las lecturas antes de escribir.
        const usuarioDoc = await transaction.get(usuarioRef);
        const empleadoDoc = await transaction.get(empleadoRef);
        const bloqueoDoc = await transaction.get(bloqueoRef);
        const existenteDoc = await transaction.get(turnoRef);

        const consulta = db.collection("turnos")
          .where("empleadoId", "==", empleadoId)
          .where("activo", "==", true);

        const turnosDoc = await transaction.get(consulta);

        // 4. Comprobar el rol del responsable.
        const usuario = usuarioDoc.data();

        if (
          !usuarioDoc.exists ||
          usuario.rol !== "responsable" ||
          usuario.activo !== true
        ) {
          throw new HttpsError(
            "permission-denied",
            "No tienes permisos para asignar turnos."
          );
        }

        // 5. Comprobar el empleado.
        const empleado = empleadoDoc.data();

        if (
          !empleadoDoc.exists ||
          empleado.activo !== true ||
          !["centro", "jardines", "mirador"]
            .includes(empleado.hotelId)
        ) {
          throw new HttpsError(
            "failed-precondition",
            "El empleado no está disponible."
          );
        }

        // 6. Evitar duplicados exactos.
        if (existenteDoc.exists) {
          const existente = existenteDoc.data();

          if (
            existente.empleadoId === empleadoId &&
            existente.fecha === fecha &&
            existente.horaInicio === horaInicio &&
            existente.horaFin === horaFin &&
            existente.activo === true
          ) {
            return {
              estado: "EXISTENTE",
              turnoId,
              mensaje: "El turno ya estaba guardado.",
            };
          }

          throw new HttpsError(
            "already-exists",
            "El identificador ya está ocupado."
          );
        }

        const inicioNuevo = Date.parse(
          `${fecha}T00:00:00Z`
        ) + horaInicio * 3600000;

        const finNuevo = Date.parse(
          `${fecha}T00:00:00Z`
        ) + horaFin * 3600000;

        const lunes = obtenerInicioSemana(fecha);
        const lunesSiguiente = lunes + 7 * 86400000;

        let horasSemanales = horaFin - horaInicio;

        // 7. RN01, RN02 y RN03.
        for (const doc of turnosDoc.docs) {
          const turno = doc.data();

          if (
            !fechaValida(turno.fecha) ||
            !Number.isInteger(turno.horaInicio) ||
            !Number.isInteger(turno.horaFin) ||
            turno.horaInicio < 0 ||
            turno.horaFin > 24 ||
            turno.horaInicio >= turno.horaFin
          ) {
            throw new HttpsError(
              "failed-precondition",
              "Existe un turno con datos incorrectos."
            );
          }

          const diaTurno = Date.parse(
            `${turno.fecha}T00:00:00Z`
          );

          const inicio = diaTurno +
            turno.horaInicio * 3600000;

          const fin = diaTurno +
            turno.horaFin * 3600000;

          // RN01: solapamientos.
          if (inicioNuevo < fin && finNuevo > inicio) {
            throw new HttpsError(
              "failed-precondition",
              "RN01: solapamiento con otro turno."
            );
          }

          // RN02: descanso mínimo.
          const descanso =
            inicioNuevo >= fin
              ? inicioNuevo - fin
              : inicio >= finNuevo
                ? inicio - finNuevo
                : 0;

          if (descanso < HORAS_DESCANSO * 3600000) {
            throw new HttpsError(
              "failed-precondition",
              "RN02: descanso inferior a 12 horas."
            );
          }

          // RN03: jornada semanal.
          if (
            diaTurno >= lunes &&
            diaTurno < lunesSiguiente
          ) {
            horasSemanales +=
              turno.horaFin - turno.horaInicio;
          }
        }

        const superaHoras =
          horasSemanales > empleado.horasSemanales;

        // 8. Escrituras dentro de la transacción.
        const versionAnterior =
          bloqueoDoc.exists &&
          Number.isInteger(bloqueoDoc.data().version)
            ? bloqueoDoc.data().version
            : 0;

        transaction.set(bloqueoRef, {
          version: versionAnterior + 1,
        });

        transaction.create(turnoRef, {
          empleadoId,
          hotelId: empleado.hotelId,
          departamento: empleado.departamento,
          fecha,
          horaInicio,
          horaFin,
          activo: true,
        });

        return {
          estado: superaHoras
            ? "ADVERTENCIA"
            : "VALIDA",
          turnoId,
          mensaje: superaHoras
            ? "RN03: se supera la jornada semanal."
            : "Turno guardado correctamente.",
        };
      }
    );

    return resultado;
  }
);
