const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function esUuidValido(valor) {
  return typeof valor === "string" && UUID_REGEX.test(valor.trim());
}

function normalizarId(valor) {
  if (typeof valor !== "string") return null;
  const limpio = valor.trim();
  return limpio.length > 0 ? limpio : null;
}

/**
 * Evalua la propiedad comercial sin asumir que `auth_id` y `usuario_id` son equivalentes.
 *
 * - `comercios.auth_id` tiene FK unica hacia `auth.users(id)` (usada por Backend/SQL).
 * - `comercios.usuario_id` es escrita por el portal Web con `session.user.id` para permitir
 *   varios negocios por cuenta.
 * - Si ambas columnas estan presentes y difieren, existe conflicto de propiedad y se rechaza.
 * - Nunca acepta un comercio sin propietario ni de otro usuario.
 */
export function evaluarPropiedadComercio(comercio, userId) {
  const usuarioSolicitante = normalizarId(userId);
  if (!comercio || !usuarioSolicitante) {
    return { autorizado: false, motivo: "sin_usuario" };
  }

  const authId = normalizarId(comercio.auth_id);
  const usuarioId = normalizarId(comercio.usuario_id);

  if (!authId && !usuarioId) {
    return { autorizado: false, motivo: "sin_propietario" };
  }

  if (authId && usuarioId && authId !== usuarioId) {
    return { autorizado: false, motivo: "conflicto_propiedad" };
  }

  if (authId) {
    if (authId === usuarioSolicitante) {
      return { autorizado: true, motivo: usuarioId ? "ambos" : "auth_id" };
    }
    return { autorizado: false, motivo: "comercio_ajeno" };
  }

  if (usuarioId === usuarioSolicitante) {
    return { autorizado: true, motivo: "usuario_id" };
  }

  return { autorizado: false, motivo: "comercio_ajeno" };
}

/**
 * Evalua por separado la vigencia economica de la afiliacion mensual y
 * la habilitacion administrativa (`comercios.activo`).
 */
export function evaluarEstadoAfiliacion(comercio, ahora = new Date()) {
  const ahoraMs = ahora instanceof Date ? ahora.getTime() : new Date(ahora).getTime();
  const inicioAt = comercio?.afiliacion_inicio_at || null;
  const vigenteHastaRaw = comercio?.afiliacion_vigente_hasta || null;

  let codigo = "sin_acreditar";
  let etiqueta = "Sin acreditar";
  let vigente = false;
  let vencida = false;
  let vigenteHasta = null;

  if (vigenteHastaRaw) {
    const fechaVencimiento = new Date(vigenteHastaRaw);
    if (!Number.isNaN(fechaVencimiento.getTime())) {
      vigenteHasta = fechaVencimiento.toISOString();
      if (fechaVencimiento.getTime() > ahoraMs) {
        codigo = "vigente";
        etiqueta = "Afiliación vigente";
        vigente = true;
      } else {
        codigo = "vencida";
        etiqueta = "Afiliación vencida";
        vencida = true;
      }
    }
  }

  const administrativamenteHabilitado = comercio?.activo === true;
  const suspendidoAdministrativamente = comercio?.activo === false;
  const estadoAdministrativo = suspendidoAdministrativamente
    ? "suspendido"
    : administrativamenteHabilitado
    ? "habilitado"
    : "desconocido";

  return {
    codigo,
    etiqueta,
    vigente,
    vencida,
    sinAcreditar: codigo === "sin_acreditar",
    inicioAt,
    vigenteHasta,
    administrativamenteHabilitado,
    suspendidoAdministrativamente,
    estadoAdministrativo,
    visibleEnApp: administrativamenteHabilitado && vigente,
  };
}

export function formatearFechaVigencia(isoString) {
  if (!isoString) return "Sin registro";
  const fecha = new Date(isoString);
  if (Number.isNaN(fecha.getTime())) return "Sin registro";
  return new Intl.DateTimeFormat("es-MX", {
    dateStyle: "medium",
    timeStyle: "short",
    timeZone: "UTC",
  }).format(fecha) + " UTC";
}

export function formatearFechaCorta(isoString) {
  if (!isoString) return "Sin registro";
  const fecha = new Date(isoString);
  if (Number.isNaN(fecha.getTime())) return "Sin registro";
  return new Intl.DateTimeFormat("es-MX", {
    dateStyle: "medium",
    timeZone: "UTC",
  }).format(fecha);
}

/**
 * Determina si el backend ya reflejo en Supabase la acreditacion del pago especifico.
 * La RPC `registrar_pago_afiliacion_mensual` registra el PaymentIntent (`pi_...`)
 * en `historial_pagos.stripe_session_id`. Solo confirma cuando existe dicho registro
 * para el comercio correcto, con estado `completado` y `periodo_inicio`/`periodo_fin` validos.
 */
export function detectarConfirmacionBackend({
  comercioAnterior,
  comercioActual,
  historialActual = [],
  paymentIntentId,
}) {
  if (!comercioActual?.id || typeof paymentIntentId !== "string") {
    return false;
  }

  const piEsperado = paymentIntentId.trim();
  if (!piEsperado.startsWith("pi_") || piEsperado.length <= 3) {
    return false;
  }

  if (comercioAnterior?.id && comercioActual.id !== comercioAnterior.id) {
    return false;
  }

  if (!Array.isArray(historialActual) || historialActual.length === 0) {
    return false;
  }

  return historialActual.some((item) => {
    if (!item || typeof item !== "object") return false;
    if (item.stripe_session_id !== piEsperado) return false;
    if (item.comercio_id !== comercioActual.id) return false;

    const estado = String(item.estado || "").trim().toLowerCase();
    if (estado !== "completado") return false;

    const inicioMs = item.periodo_inicio ? Date.parse(item.periodo_inicio) : Number.NaN;
    const finMs = item.periodo_fin ? Date.parse(item.periodo_fin) : Number.NaN;

    return Number.isFinite(inicioMs) && Number.isFinite(finMs) && finMs > inicioMs;
  });
}
