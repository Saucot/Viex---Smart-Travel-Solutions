import { esUuidValido, evaluarPropiedadComercio } from "./afiliacion-estado";

export const COMERCIOS_CUPONES_COLUMNAS =
  "id, nombre, activo, usuario_id, auth_id";

export const CUPONES_COLUMNAS =
  "id, comercio_id, titulo, codigo_qr, acertijo_id, activo, created_at";

export const ACERTIJOS_COLUMNAS =
  "id, comercio_id, pregunta, respuesta_correcta, activo, created_at";

export const ERRORES_CANJE = Object.freeze({
  NO_AUTENTICADO: "Inicia sesión para continuar.",
  TOKEN_INVALIDO: "El código QR no corresponde a un cupón obtenido.",
  CUPON_YA_CANJEADO: "Este cupón ya fue utilizado anteriormente.",
  CUPON_NO_DISPONIBLE: "Esta promoción ya no está disponible o expiró.",
  CUPON_VENCIDO: "Este cupón ya venció y no puede canjearse.",
  CUPON_EXPIRADO: "Este cupón ya expiró y no puede canjearse.",
  CUPON_AGOTADO: "Se alcanzó el límite global de canjes.",
  CANJE_NO_AUTORIZADO: "Este cupón pertenece a otro comercio o no tienes permiso.",
  COMERCIO_NO_AUTORIZADO: "No tienes permiso para operar en este comercio.",
});

const CODIGO_PROMOCIONAL_REGEX = /^VIEX-/i;
const ADMIN_EMAIL = "viexcomercio@gmail.com";

function esCandidatoAdminSesion(user) {
  if (!user || typeof user !== "object") return false;
  if (user.app_metadata?.role === "admin") return true;
  const email = typeof user.email === "string" ? user.email.trim().toLowerCase() : "";
  return email === ADMIN_EMAIL;
}

function normalizarTextoError(error) {
  if (!error) return "";
  if (typeof error === "string") return error.trim();
  return `${error.message || ""} ${error.details || ""} ${error.hint || ""}`.trim();
}

function esErrorConexion(error) {
  if (!error) return false;
  if (error instanceof TypeError || error?.name === "TypeError") return true;

  const texto = normalizarTextoError(error).toLowerCase();
  if (!texto) return false;

  return (
    texto.includes("failed to fetch") ||
    texto.includes("networkerror") ||
    texto.includes("fetch failed") ||
    texto.includes("load failed") ||
    texto.includes("econnrefused") ||
    texto.includes("network")
  );
}

function esErrorNoAutenticado(error) {
  if (!error) return false;
  const codigo = typeof error.code === "string" ? error.code.trim() : "";
  const status = typeof error.status === "number" ? error.status : null;
  const texto = normalizarTextoError(error).toLowerCase();

  return (
    status === 401 ||
    codigo === "PGRST301" ||
    texto.includes("jwt") ||
    texto.includes("not authenticated") ||
    texto.includes("invalid token")
  );
}

function esErrorPermisosRls(error) {
  if (!error) return false;
  const codigo = typeof error.code === "string" ? error.code.trim() : "";
  const status = typeof error.status === "number" ? error.status : null;
  const texto = normalizarTextoError(error).toLowerCase();

  return (
    codigo === "42501" ||
    status === 403 ||
    texto.includes("permission denied") ||
    texto.includes("insufficient_privilege") ||
    texto.includes("row-level security") ||
    texto.includes("violates row-level security")
  );
}

function errorClienteNoDisponible() {
  return {
    ok: false,
    error: {
      codigo: "CONFIGURACION",
      tipo: "configuracion",
      mensaje: "No se pudo inicializar la conexión con Supabase.",
    },
  };
}

function errorPropiedadComercio(motivo) {
  const mensaje =
    motivo === "conflicto_propiedad"
      ? "Este comercio tiene identificadores de propiedad contradictorios y no puede operar desde este módulo."
      : motivo === "sin_propietario"
      ? "Este comercio no tiene propietario asignado y no puede administrarse."
      : ERRORES_CANJE.COMERCIO_NO_AUTORIZADO;

  return {
    ok: false,
    error: {
      codigo: "COMERCIO_NO_AUTORIZADO",
      tipo: "no_autorizado",
      motivo,
      mensaje,
    },
  };
}

function verificarAccesoComercio(comercio, userId, { esAdmin = false } = {}) {
  if (!comercio || !esUuidValido(comercio.id)) {
    return {
      ok: false,
      error: {
        codigo: "COMERCIO_INVALIDO",
        tipo: "validacion",
        mensaje: "Selecciona un comercio válido para continuar.",
      },
    };
  }

  if (typeof userId !== "string" || !userId.trim()) {
    return errorPropiedadComercio("sin_usuario");
  }

  if (esAdmin === true) {
    return { ok: true };
  }

  const propiedad = evaluarPropiedadComercioCupones(comercio, userId);
  if (!propiedad.autorizado) {
    return errorPropiedadComercio(propiedad.motivo);
  }

  return { ok: true };
}

/**
 * Evalúa la propiedad comercial conforme a M03 (usuario_id / auth_id sin conflicto).
 */
export function evaluarPropiedadComercioCupones(comercio, userId) {
  return evaluarPropiedadComercio(comercio, userId);
}

export function filtrarComerciosPropiosCupones(comercios, userId) {
  if (!Array.isArray(comercios) || typeof userId !== "string" || !userId.trim()) {
    return [];
  }
  return comercios.filter(
    (comercio) => evaluarPropiedadComercioCupones(comercio, userId).autorizado
  );
}

/**
 * Valida el token UUID individual generado por Flutter antes de llamar al Backend.
 * Distingue explícitamente el código promocional general (`VIEX-...`) del token individual.
 */
export function validarTokenCanje(valorEntrada) {
  const limpio = typeof valorEntrada === "string" ? valorEntrada.trim() : "";
  if (!limpio) {
    return {
      valido: false,
      codigo: "token_vacio",
      mensaje: "Escanea o ingresa el token UUID individual del cupón del cliente.",
    };
  }

  if (CODIGO_PROMOCIONAL_REGEX.test(limpio)) {
    return {
      valido: false,
      codigo: "codigo_promocional",
      mensaje:
        "Ingresaste el código promocional general (codigo_qr). Escanea o pega el token UUID individual del QR del cliente.",
    };
  }

  if (!esUuidValido(limpio)) {
    return {
      valido: false,
      codigo: "formato_invalido",
      mensaje:
        "Formato inválido. Escanea o pega el token UUID individual del cupón obtenido por el cliente.",
    };
  }

  return {
    valido: true,
    token: limpio,
  };
}

/**
 * Clasifica errores reales de `canjear_cupon`, red, sesión y permisos M03.
 */
export function clasificarErrorCanje(error) {
  if (!error) {
    return {
      codigo: "ERROR_DESCONOCIDO",
      tipo: "backend",
      mensaje: "No se pudo completar el canje en este momento.",
    };
  }

  if (esErrorConexion(error)) {
    return {
      codigo: "ERROR_CONEXION",
      tipo: "conexion",
      mensaje:
        "Error de conexión al intentar canjear el cupón. Verifica tu conexión e inténtalo nuevamente.",
    };
  }

  const mensajeRaw = typeof error.message === "string" ? error.message.trim() : "";
  const mensajeUpper = mensajeRaw.toUpperCase();

  for (const clave of Object.keys(ERRORES_CANJE)) {
    if (mensajeRaw === clave || mensajeUpper.includes(clave)) {
      const tipo =
        clave === "NO_AUTENTICADO"
          ? "no_autenticado"
          : clave === "CANJE_NO_AUTORIZADO" || clave === "COMERCIO_NO_AUTORIZADO"
          ? "no_autorizado"
          : "negocio";

      return {
        codigo: clave,
        tipo,
        mensaje: ERRORES_CANJE[clave],
      };
    }
  }

  if (esErrorNoAutenticado(error)) {
    return {
      codigo: "NO_AUTENTICADO",
      tipo: "no_autenticado",
      mensaje: ERRORES_CANJE.NO_AUTENTICADO,
    };
  }

  if (esErrorPermisosRls(error)) {
    return {
      codigo: "CANJE_NO_AUTORIZADO",
      tipo: "no_autorizado",
      mensaje: ERRORES_CANJE.CANJE_NO_AUTORIZADO,
    };
  }

  return {
    codigo: "ERROR_BACKEND",
    tipo: "backend",
    mensaje: mensajeRaw
      ? `No se pudo canjear: ${mensajeRaw}`
      : "No se pudo completar el canje en este momento.",
  };
}

/**
 * Clasifica errores de lectura o escritura en cupones/acertijos respetando M03.
 */
export function clasificarErrorGestionComercial(
  error,
  recurso = "registro",
  operacion = "operar"
) {
  if (!error) {
    return {
      codigo: "ERROR_DESCONOCIDO",
      tipo: "backend",
      mensaje: `No se pudo ${operacion} el ${recurso} en este momento.`,
    };
  }

  if (esErrorConexion(error)) {
    return {
      codigo: "ERROR_CONEXION",
      tipo: "conexion",
      mensaje: `Error de conexión al ${operacion} el ${recurso}. Inténtalo nuevamente.`,
    };
  }

  if (esErrorNoAutenticado(error)) {
    return {
      codigo: "NO_AUTENTICADO",
      tipo: "no_autenticado",
      mensaje: "Tu sesión expiró o no es válida. Inicia sesión nuevamente.",
    };
  }

  const codigo = typeof error.code === "string" ? error.code.trim() : null;

  if (esErrorPermisosRls(error)) {
    if (recurso === "cupón" && operacion === "borrar") {
      return {
        codigo: codigo || "42501",
        tipo: "no_autorizado",
        mensaje:
          "No tienes permiso para eliminar cupones (usa el botón Activo/Inactivo para desactivarlo).",
      };
    }
    return {
      codigo: codigo || "42501",
      tipo: "no_autorizado",
      mensaje: `No tienes permisos de autorización M03 para ${operacion} este ${recurso}.`,
    };
  }

  if (codigo === "23503" && recurso === "cupón" && operacion === "borrar") {
    return {
      codigo,
      tipo: "restriccion",
      mensaje:
        "No se puede borrar porque este cupón ya fue obtenido por usuarios; usa el botón Activo/Inactivo para desactivarlo.",
    };
  }

  if (codigo === "PGRST116") {
    return {
      codigo,
      tipo: "no_encontrado",
      mensaje: `El ${recurso} no existe o no pertenece al comercio seleccionado.`,
    };
  }

  return {
    codigo: codigo || "ERROR_BACKEND",
    tipo: "backend",
    mensaje: error.message
      ? `Error al ${operacion} ${recurso}: ${error.message}`
      : `No se pudo ${operacion} el ${recurso}.`,
  };
}

export function normalizarEstadisticasCupones(rows) {
  if (!Array.isArray(rows)) return {};
  const mapa = {};
  for (const row of rows) {
    if (!row || !row.cupon_id) continue;
    mapa[row.cupon_id] = {
      obtenidos: Number(row.total_obtenidos || 0),
      canjeados: Number(row.total_canjeados || 0),
    };
  }
  return mapa;
}

/**
 * Verifica si el navegador soporta cámara (`getUserMedia`) y detección nativa de QR (`BarcodeDetector`).
 */
export async function detectarSoporteLectorQr({ win, nav } = {}) {
  const ventana =
    win !== undefined ? win : typeof window !== "undefined" ? window : null;
  const navegador =
    nav !== undefined ? nav : typeof navigator !== "undefined" ? navigator : null;

  if (!navegador?.mediaDevices || typeof navegador.mediaDevices.getUserMedia !== "function") {
    return {
      disponible: false,
      motivo: "sin_camara",
      mensaje:
        "Este navegador no permite acceso a la cámara. Ingresa o pega el token UUID manualmente (o usa un lector USB).",
    };
  }

  if (!ventana || typeof ventana.BarcodeDetector !== "function") {
    return {
      disponible: false,
      motivo: "sin_barcode_detector",
      mensaje:
        "Este navegador no soporta lectura nativa de códigos QR. Ingresa o pega el token UUID manualmente (o usa un lector USB).",
    };
  }

  if (typeof ventana.BarcodeDetector.getSupportedFormats === "function") {
    try {
      const formatos = await ventana.BarcodeDetector.getSupportedFormats();
      if (Array.isArray(formatos) && !formatos.includes("qr_code")) {
        return {
          disponible: false,
          motivo: "sin_qr_code",
          mensaje:
            "El lector nativo del navegador no soporta códigos QR. Ingresa o pega el token UUID manualmente.",
        };
      }
    } catch {
      // Si la consulta de formatos falla, se valida al instanciar BarcodeDetector.
    }
  }

  return { disponible: true };
}

/**
 * Guardia síncrona para impedir dobles pulsaciones y solicitudes concurrentes de canje.
 */
export function crearCoordinadorCanje() {
  let enCurso = false;

  return {
    estaEnCurso() {
      return enCurso;
    },
    async ejecutar(operacionAsync) {
      if (enCurso) {
        return {
          ok: false,
          ignorado: true,
          motivo: "solicitud_en_curso",
        };
      }

      enCurso = true;
      try {
        return await operacionAsync();
      } finally {
        enCurso = false;
      }
    },
  };
}

export async function cargarComerciosUsuarioCupones(supabase) {
  if (!supabase) return errorClienteNoDisponible();

  try {
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (authError || !authData?.user) {
      return {
        ok: false,
        error: {
          codigo: "NO_AUTENTICADO",
          tipo: "no_autenticado",
          mensaje: ERRORES_CANJE.NO_AUTENTICADO,
        },
      };
    }

    const user = authData.user;
    const candidatoAdmin = esCandidatoAdminSesion(user);

    let query = supabase
      .from("comercios")
      .select(COMERCIOS_CUPONES_COLUMNAS);

    if (!candidatoAdmin) {
      query = query.or(`usuario_id.eq.${user.id},auth_id.eq.${user.id}`);
    }

    const { data, error } = await query.order("nombre", { ascending: true });

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "comercio", "consultar"),
      };
    }

    const filas = Array.isArray(data) ? data : [];
    const hayComerciosTerceros =
      candidatoAdmin &&
      filas.some(
        (c) => esUuidValido(c?.id) && !evaluarPropiedadComercioCupones(c, user.id).autorizado
      );
    const comercios = hayComerciosTerceros
      ? filas.filter((c) => esUuidValido(c?.id))
      : filtrarComerciosPropiosCupones(filas, user.id);
    const comerciosOmitidosPorConflicto = hayComerciosTerceros
      ? 0
      : filas.filter(
          (c) => evaluarPropiedadComercioCupones(c, user.id).motivo === "conflicto_propiedad"
        ).length;

    return {
      ok: true,
      user,
      esAdmin: candidatoAdmin,
      comercios,
      comerciosOmitidosPorConflicto,
    };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "comercio", "consultar"),
    };
  }
}

export async function cargarEstadisticasComercio(
  supabase,
  { comercio, userId, esAdmin = false }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  try {
    const { data, error } = await supabase.rpc("estadisticas_cupones_comercio", {
      p_comercio_id: comercio.id,
    });

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "estadísticas", "cargar"),
      };
    }

    return {
      ok: true,
      estadisticas: normalizarEstadisticasCupones(data),
    };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "estadísticas", "cargar"),
    };
  }
}

export async function cargarDatosCuponesComercio(
  supabase,
  { comercio, userId, esAdmin = false }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  try {
    const [resCupones, resAcertijos, resEstadisticas] = await Promise.all([
      supabase
        .from("cupones")
        .select(CUPONES_COLUMNAS)
        .eq("comercio_id", comercio.id)
        .order("created_at", { ascending: false }),
      supabase
        .from("acertijos")
        .select(ACERTIJOS_COLUMNAS)
        .eq("comercio_id", comercio.id)
        .order("created_at", { ascending: false }),
      cargarEstadisticasComercio(supabase, { comercio, userId, esAdmin }),
    ]);

    const errores = [];
    if (resCupones.error) {
      errores.push(
        clasificarErrorGestionComercial(resCupones.error, "cupones", "cargar").mensaje
      );
    }
    if (resAcertijos.error) {
      errores.push(
        clasificarErrorGestionComercial(resAcertijos.error, "acertijos", "cargar").mensaje
      );
    }
    if (!resEstadisticas.ok && resEstadisticas.error?.mensaje) {
      errores.push(resEstadisticas.error.mensaje);
    }

    return {
      ok: errores.length === 0,
      cupones: resCupones.error ? [] : resCupones.data || [],
      acertijos: resAcertijos.error ? [] : resAcertijos.data || [],
      estadisticas: resEstadisticas.ok ? resEstadisticas.estadisticas : {},
      error:
        errores.length > 0
          ? {
              codigo: "CARGA_PARCIAL",
              tipo: "backend",
              mensaje: errores.join(" "),
            }
          : null,
    };
  } catch (err) {
    return {
      ok: false,
      cupones: [],
      acertijos: [],
      estadisticas: {},
      error: clasificarErrorGestionComercial(err, "cupones", "cargar"),
    };
  }
}

/**
 * Ejecuta el canje comercial mediante la RPC `canjear_cupon` validando
 * previamente formato UUID del token individual y propiedad M03 del comercio.
 */
export async function canjearCuponIndividual(
  supabase,
  { comercio, userId, esAdmin = false, tokenEntrada, recargarEstadisticas = true }
) {
  if (!supabase) return errorClienteNoDisponible();

  const validacion = validarTokenCanje(tokenEntrada);
  if (!validacion.valido) {
    return {
      ok: false,
      error: {
        codigo: validacion.codigo.toUpperCase(),
        tipo: "validacion",
        mensaje: validacion.mensaje,
      },
    };
  }

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  let canjeId;
  let errorRpc;
  try {
    const respuesta = await supabase.rpc("canjear_cupon", {
      p_token_canje: validacion.token,
      p_comercio_id: comercio.id,
    });
    canjeId = respuesta?.data;
    errorRpc = respuesta?.error;
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorCanje(err),
    };
  }

  if (errorRpc) {
    return {
      ok: false,
      error: clasificarErrorCanje(errorRpc),
    };
  }

  if (!esUuidValido(canjeId)) {
    return {
      ok: false,
      error: {
        codigo: "RESPUESTA_INVALIDA",
        tipo: "backend",
        mensaje: "El servidor no devolvió un identificador de canje válido.",
      },
    };
  }

  let estadisticas = null;
  let estadisticasActualizadas = false;
  let errorEstadisticas = null;

  if (recargarEstadisticas) {
    const resStats = await cargarEstadisticasComercio(supabase, { comercio, userId, esAdmin });
    if (resStats.ok) {
      estadisticas = resStats.estadisticas;
      estadisticasActualizadas = true;
    } else {
      errorEstadisticas = resStats.error?.mensaje || "No se pudieron refrescar las estadísticas.";
    }
  }

  return {
    ok: true,
    canjeId: canjeId.trim(),
    estadisticas,
    estadisticasActualizadas,
    errorEstadisticas,
  };
}

export async function crearAcertijoComercio(
  supabase,
  { comercio, userId, esAdmin = false, pregunta, respuestaCorrecta }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  const preguntaLimpia = typeof pregunta === "string" ? pregunta.trim() : "";
  const respuestaLimpia =
    typeof respuestaCorrecta === "string" ? respuestaCorrecta.trim() : "";

  if (!preguntaLimpia || !respuestaLimpia) {
    return {
      ok: false,
      error: {
        codigo: "VALIDACION",
        tipo: "validacion",
        mensaje: "Escribe tanto la pregunta como la respuesta correcta del acertijo.",
      },
    };
  }

  try {
    const { data, error } = await supabase
      .from("acertijos")
      .insert([
        {
          comercio_id: comercio.id,
          pregunta: preguntaLimpia,
          respuesta_correcta: respuestaLimpia,
          activo: true,
        },
      ])
      .select(ACERTIJOS_COLUMNAS)
      .single();

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "acertijo", "crear"),
      };
    }

    return { ok: true, acertijo: data };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "acertijo", "crear"),
    };
  }
}

export async function alternarEstadoAcertijoComercio(
  supabase,
  { comercio, userId, esAdmin = false, acertijoId, estadoActual }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  if (!esUuidValido(acertijoId) || typeof estadoActual !== "boolean") {
    return {
      ok: false,
      error: {
        codigo: "VALIDACION",
        tipo: "validacion",
        mensaje: "Identificador o estado de acertijo inválido.",
      },
    };
  }

  try {
    const nuevoEstado = !estadoActual;
    const { data, error } = await supabase
      .from("acertijos")
      .update({ activo: nuevoEstado })
      .eq("id", acertijoId)
      .eq("comercio_id", comercio.id)
      .select(ACERTIJOS_COLUMNAS)
      .maybeSingle();

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "acertijo", "actualizar"),
      };
    }

    if (!data) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(
          { code: "PGRST116" },
          "acertijo",
          "actualizar"
        ),
      };
    }

    return { ok: true, acertijo: data };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "acertijo", "actualizar"),
    };
  }
}

export async function crearCuponComercio(
  supabase,
  { comercio, userId, esAdmin = false, titulo, requiereAcertijo = false, acertijoId = null, codigoQr }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  const tituloLimpio = typeof titulo === "string" ? titulo.trim() : "";
  if (!tituloLimpio) {
    return {
      ok: false,
      error: {
        codigo: "VALIDACION",
        tipo: "validacion",
        mensaje: "Por favor, ingresa el título del cupón y selecciona un comercio.",
      },
    };
  }

  if (requiereAcertijo && !esUuidValido(acertijoId)) {
    return {
      ok: false,
      error: {
        codigo: "VALIDACION",
        tipo: "validacion",
        mensaje: "Selecciona un acertijo activo válido o desmarca la opción de acertijo.",
      },
    };
  }

  const codigoPromocional =
    typeof codigoQr === "string" && codigoQr.trim()
      ? codigoQr.trim()
      : `VIEX-${Date.now().toString().slice(-6)}-${Math.floor(Math.random() * 1000)}`;

  // M03: `cupones` valida propiedad mediante `comercio_id -> comercios`, sin enviar `usuario_id`.
  const payload = {
    comercio_id: comercio.id,
    titulo: tituloLimpio,
    codigo_qr: codigoPromocional,
    acertijo_id: requiereAcertijo ? acertijoId : null,
    activo: true,
  };

  try {
    const { data, error } = await supabase
      .from("cupones")
      .insert([payload])
      .select(CUPONES_COLUMNAS)
      .single();

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "cupón", "crear"),
      };
    }

    return { ok: true, cupon: data };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "cupón", "crear"),
    };
  }
}

export async function alternarEstadoCuponComercio(
  supabase,
  { comercio, userId, esAdmin = false, cuponId, estadoActual }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  if (!esUuidValido(cuponId) || typeof estadoActual !== "boolean") {
    return {
      ok: false,
      error: {
        codigo: "VALIDACION",
        tipo: "validacion",
        mensaje: "Identificador o estado de cupón inválido.",
      },
    };
  }

  try {
    const nuevoEstado = !estadoActual;
    const { data, error } = await supabase
      .from("cupones")
      .update({ activo: nuevoEstado })
      .eq("id", cuponId)
      .eq("comercio_id", comercio.id)
      .select(CUPONES_COLUMNAS)
      .maybeSingle();

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "cupón", "actualizar"),
      };
    }

    if (!data) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(
          { code: "PGRST116" },
          "cupón",
          "actualizar"
        ),
      };
    }

    return { ok: true, cupon: data };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "cupón", "actualizar"),
    };
  }
}

export async function borrarCuponComercio(
  supabase,
  { comercio, userId, esAdmin = false, cuponId }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId, { esAdmin });
  if (!acceso.ok) return acceso;

  if (!esUuidValido(cuponId)) {
    return {
      ok: false,
      error: {
        codigo: "VALIDACION",
        tipo: "validacion",
        mensaje: "Identificador de cupón inválido.",
      },
    };
  }

  try {
    const { data, error } = await supabase
      .from("cupones")
      .delete()
      .eq("id", cuponId)
      .eq("comercio_id", comercio.id)
      .select("id")
      .maybeSingle();

    if (error) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial(error, "cupón", "borrar"),
      };
    }

    if (!data) {
      return {
        ok: false,
        error: clasificarErrorGestionComercial({ code: "PGRST116" }, "cupón", "borrar"),
      };
    }

    return { ok: true, id: data.id };
  } catch (err) {
    return {
      ok: false,
      error: clasificarErrorGestionComercial(err, "cupón", "borrar"),
    };
  }
}
