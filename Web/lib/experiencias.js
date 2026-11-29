import { esUuidValido, evaluarPropiedadComercio } from "./afiliacion-estado";

export const EXPERIENCIA_LIMITES = Object.freeze({
  tituloMin: 1,
  tituloMax: 150,
  descripcionMin: 1,
  descripcionMax: 2000,
  costoMin: 0,
  costoMax: 99999999.99,
  maxDecimalesCosto: 2,
});

export const EXPERIENCIAS_COLUMNAS =
  "id, comercio_id, titulo, descripcion, costo_estimado, activo, created_at";

export const COMERCIOS_EXPERIENCIAS_COLUMNAS =
  "id, nombre, categoria, activo, usuario_id, auth_id, afiliacion_inicio_at, afiliacion_vigente_hasta";

const COSTO_DECIMAL_REGEX = /^\d+(?:\.\d+)?$/;

function normalizarId(valor) {
  if (typeof valor !== "string") return null;
  const limpio = valor.trim();
  return limpio.length > 0 ? limpio : null;
}

/**
 * Evalua si el usuario autenticado puede administrar experiencias de un comercio.
 *
 * Alinea la verificacion con el contrato RLS confirmado de `public.experiencias`:
 * - La propiedad se basa en `comercios.usuario_id = auth.uid()`.
 * - Rechaza comercios con identificadores contradictorios (`auth_id !== usuario_id`).
 * - Rechaza comercios ajenos, sin propietario o sin `usuario_id`.
 * - Permite administrar experiencias aunque la afiliacion este vencida o sin acreditar.
 */
export function evaluarPropiedadComercioExperiencias(comercio, userId) {
  const base = evaluarPropiedadComercio(comercio, userId);
  if (!base.autorizado) {
    return base;
  }

  const usuarioSolicitante = normalizarId(userId);
  const usuarioIdComercio = normalizarId(comercio?.usuario_id);

  if (!usuarioIdComercio || usuarioIdComercio !== usuarioSolicitante) {
    return { autorizado: false, motivo: "sin_usuario_id" };
  }

  return base;
}

export function filtrarComerciosPropiosExperiencias(comercios, userId) {
  if (!Array.isArray(comercios) || !normalizarId(userId)) {
    return [];
  }
  return comercios.filter(
    (comercio) => evaluarPropiedadComercioExperiencias(comercio, userId).autorizado
  );
}

/**
 * Valida `costo_estimado` conforme a `numeric(10,2)` no negativo en MXN.
 */
export function validarCostoEstimado(valorEntrada) {
  if (valorEntrada === null || valorEntrada === undefined) {
    return {
      valido: false,
      error: "El costo estimado es obligatorio (ingresa 0 si la experiencia es gratuita).",
    };
  }

  if (typeof valorEntrada === "number") {
    if (!Number.isFinite(valorEntrada)) {
      return { valido: false, error: "El costo estimado debe ser un número válido." };
    }
    if (valorEntrada < EXPERIENCIA_LIMITES.costoMin) {
      return { valido: false, error: "El costo estimado no puede ser negativo." };
    }
    if (valorEntrada > EXPERIENCIA_LIMITES.costoMax) {
      return {
        valido: false,
        error: "El costo estimado no puede exceder $99,999,999.99 MXN.",
      };
    }

    const textoNumero = String(valorEntrada);
    if (textoNumero.includes("e") || textoNumero.includes("E")) {
      return {
        valido: false,
        error: "Ingresa el costo estimado en formato decimal estándar con máximo 2 decimales.",
      };
    }

    const partes = textoNumero.split(".");
    if (partes[1] && partes[1].length > EXPERIENCIA_LIMITES.maxDecimalesCosto) {
      return {
        valido: false,
        error: "El costo estimado admite como máximo 2 decimales.",
      };
    }

    const normalizado = valorEntrada === 0 ? 0 : Math.round(valorEntrada * 100) / 100;
    return {
      valido: true,
      valor: normalizado,
      esGratuita: normalizado === 0,
    };
  }

  if (typeof valorEntrada !== "string") {
    return { valido: false, error: "El costo estimado debe ser un número válido." };
  }

  const limpio = valorEntrada.trim();
  if (!limpio) {
    return {
      valido: false,
      error: "El costo estimado es obligatorio (ingresa 0 si la experiencia es gratuita).",
    };
  }

  if (limpio.startsWith("-")) {
    return { valido: false, error: "El costo estimado no puede ser negativo." };
  }

  if (!COSTO_DECIMAL_REGEX.test(limpio)) {
    return {
      valido: false,
      error: "Ingresa un monto numérico válido en MXN (usa punto decimal, sin símbolos ni comas).",
    };
  }

  const [parteEntera, parteDecimal = ""] = limpio.split(".");
  if (parteDecimal.length > EXPERIENCIA_LIMITES.maxDecimalesCosto) {
    return {
      valido: false,
      error: "El costo estimado admite como máximo 2 decimales.",
    };
  }

  const enterosSinCeros = parteEntera.replace(/^0+/, "") || "0";
  if (enterosSinCeros.length > 8) {
    return {
      valido: false,
      error: "El costo estimado no puede exceder $99,999,999.99 MXN.",
    };
  }

  const numero = Number(limpio);
  if (!Number.isFinite(numero) || numero > EXPERIENCIA_LIMITES.costoMax) {
    return {
      valido: false,
      error: "El costo estimado no puede exceder $99,999,999.99 MXN.",
    };
  }

  const normalizado = numero === 0 ? 0 : Math.round(numero * 100) / 100;
  return {
    valido: true,
    valor: normalizado,
    esGratuita: normalizado === 0,
  };
}

/**
 * Valida titulo, descripcion y costo_estimado conforme al contrato SQL de `public.experiencias`.
 */
export function validarDatosExperiencia({ titulo, descripcion, costo_estimado }) {
  const errores = {};

  const tituloLimpio = typeof titulo === "string" ? titulo.trim() : "";
  if (tituloLimpio.length < EXPERIENCIA_LIMITES.tituloMin) {
    errores.titulo = "El título es obligatorio (entre 1 y 150 caracteres).";
  } else if (tituloLimpio.length > EXPERIENCIA_LIMITES.tituloMax) {
    errores.titulo = `El título no puede superar ${EXPERIENCIA_LIMITES.tituloMax} caracteres.`;
  }

  const descripcionLimpia = typeof descripcion === "string" ? descripcion.trim() : "";
  if (descripcionLimpia.length < EXPERIENCIA_LIMITES.descripcionMin) {
    errores.descripcion = "La descripción es obligatoria (entre 1 y 2000 caracteres).";
  } else if (descripcionLimpia.length > EXPERIENCIA_LIMITES.descripcionMax) {
    errores.descripcion = `La descripción no puede superar ${EXPERIENCIA_LIMITES.descripcionMax} caracteres.`;
  }

  const resultadoCosto = validarCostoEstimado(costo_estimado);
  if (!resultadoCosto.valido) {
    errores.costo_estimado = resultadoCosto.error;
  }

  const listaErrores = Object.values(errores);
  if (listaErrores.length > 0) {
    return {
      valido: false,
      errores,
      mensaje: listaErrores[0],
    };
  }

  return {
    valido: true,
    errores: {},
    datos: {
      titulo: tituloLimpio,
      descripcion: descripcionLimpia,
      costo_estimado: resultadoCosto.valor,
    },
  };
}

export function esExperienciaGratuita(costo) {
  const numero = Number(costo);
  return Number.isFinite(numero) && numero === 0;
}

export function formatearCostoExperiencia(costo) {
  const numero = Number(costo);
  if (!Number.isFinite(numero) || numero < 0) {
    return "Sin definir";
  }
  if (numero === 0) {
    return "Gratuita";
  }
  return `$${numero.toLocaleString("es-MX", {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })} MXN`;
}

export function obtenerEstadoExperiencia(experiencia) {
  const publicada = experiencia?.activo === true;
  if (publicada) {
    return {
      codigo: "publicada",
      etiqueta: "Publicada",
      publicada: true,
      borrador: false,
    };
  }
  return {
    codigo: "borrador",
    etiqueta: "Borrador",
    publicada: false,
    borrador: true,
  };
}

export function normalizarExperiencia(row) {
  if (!row || typeof row !== "object") return null;
  const costoNumero = Number(row.costo_estimado);
  return {
    id: row.id,
    comercio_id: row.comercio_id,
    titulo: row.titulo ?? "",
    descripcion: row.descripcion ?? "",
    costo_estimado: Number.isFinite(costoNumero) ? Math.round(costoNumero * 100) / 100 : 0,
    activo: row.activo === true,
    created_at: row.created_at ?? null,
  };
}

/**
 * Clasifica errores devueltos por Supabase Auth / PostgREST / PostgreSQL
 * para distinguir permisos de escritura aun restringidos, rechazos RLS,
 * sesion expirada y validaciones SQL.
 */
export function clasificarErrorExperiencias(error, operacion = "operar") {
  if (!error) {
    return {
      tipo: "desconocido",
      esErrorAutorizacion: false,
      codigo: null,
      mensaje: "Ocurrió un error inesperado al procesar la experiencia.",
    };
  }

  const codigo = typeof error.code === "string" ? error.code.trim() : null;
  const status = typeof error.status === "number" ? error.status : null;
  const textoRaw = `${error.message || ""} ${error.details || ""} ${error.hint || ""}`.trim();
  const textoLower = textoRaw.toLowerCase();

  if (
    status === 401 ||
    codigo === "PGRST301" ||
    textoLower.includes("jwt") ||
    textoLower.includes("not authenticated") ||
    textoLower.includes("invalid token")
  ) {
    return {
      tipo: "no_autenticado",
      esErrorAutorizacion: true,
      codigo,
      mensaje: "Tu sesión expiró o no es válida. Vuelve a iniciar sesión para continuar.",
    };
  }

  if (
    textoLower.includes("row-level security") ||
    textoLower.includes("violates row-level security")
  ) {
    return {
      tipo: "rls_denegado",
      esErrorAutorizacion: true,
      codigo,
      mensaje:
        "No tienes autorización para gestionar experiencias de este comercio (validación de propiedad RLS).",
    };
  }

  if (
    codigo === "42501" ||
    status === 403 ||
    textoLower.includes("permission denied") ||
    textoLower.includes("insufficient_privilege")
  ) {
    const esLectura = operacion.startsWith("listar");
    return {
      tipo: esLectura ? "rls_denegado" : "permisos_escritura_pendientes",
      esErrorAutorizacion: true,
      codigo,
      mensaje: esLectura
        ? "No tienes permisos para consultar las experiencias de este comercio."
        : "Los permisos de escritura sobre experiencias aún están restringidos en Supabase. La operación está preparada y funcionará en cuanto se habilite la migración de permisos correspondiente.",
    };
  }

  if (codigo === "PGRST116") {
    return {
      tipo: "no_encontrado",
      esErrorAutorizacion: true,
      codigo,
      mensaje:
        "No se pudo completar la operación porque la experiencia no existe o no pertenece a un comercio autorizado.",
    };
  }

  if (codigo === "23514" || codigo === "22003" || codigo === "22P02" || codigo === "23503") {
    return {
      tipo: "validacion_sql",
      esErrorAutorizacion: false,
      codigo,
      mensaje:
        "Los datos de la experiencia no cumplen con las restricciones de la base de datos. Revisa título, descripción y costo estimado.",
    };
  }

  return {
    tipo: "desconocido",
    esErrorAutorizacion: false,
    codigo,
    mensaje: error.message
      ? `No se pudo ${operacion} la experiencia: ${error.message}`
      : `No se pudo ${operacion} la experiencia en este momento.`,
  };
}

function errorClienteNoDisponible() {
  return {
    ok: false,
    error: {
      tipo: "configuracion",
      esErrorAutorizacion: false,
      codigo: null,
      mensaje: "No se pudo inicializar la conexión con Supabase.",
    },
  };
}

function errorPropiedadDenegada(motivo) {
  const mensaje =
    motivo === "conflicto_propiedad"
      ? "Este comercio tiene identificadores de propiedad contradictorios y no puede administrarse desde este módulo."
      : motivo === "sin_usuario_id"
      ? "Este comercio no está vinculado a tu usuario mediante usuario_id y no puede administrarse en experiencias."
      : "No tienes permiso para administrar experiencias de un comercio ajeno.";

  return {
    ok: false,
    error: {
      tipo: "comercio_no_autorizado",
      esErrorAutorizacion: true,
      codigo: motivo,
      mensaje,
    },
  };
}

function verificarAccesoComercio(comercio, userId) {
  if (!comercio || !esUuidValido(comercio.id)) {
    return {
      ok: false,
      error: {
        tipo: "comercio_invalido",
        esErrorAutorizacion: false,
        codigo: null,
        mensaje: "Selecciona un comercio válido para continuar.",
      },
    };
  }

  const propiedad = evaluarPropiedadComercioExperiencias(comercio, userId);
  if (!propiedad.autorizado) {
    return errorPropiedadDenegada(propiedad.motivo);
  }

  return { ok: true };
}

/**
 * Carga el usuario autenticado actual y sus comercios propios habilitados para
 * administrar experiencias (sin excepciones por correo ni bypass de propiedad).
 */
export async function cargarComerciosUsuarioExperiencias(supabase) {
  if (!supabase) return errorClienteNoDisponible();

  const { data: authData, error: authError } = await supabase.auth.getUser();
  if (authError || !authData?.user) {
    return {
      ok: false,
      error: clasificarErrorExperiencias(
        authError || { status: 401, message: "not authenticated" },
        "consultar sesión"
      ),
    };
  }

  const user = authData.user;
  const { data, error } = await supabase
    .from("comercios")
    .select(COMERCIOS_EXPERIENCIAS_COLUMNAS)
    .eq("usuario_id", user.id)
    .order("nombre", { ascending: true });

  if (error) {
    return {
      ok: false,
      error: clasificarErrorExperiencias(error, "listar comercios"),
    };
  }

  const comerciosAutorizados = filtrarComerciosPropiosExperiencias(data || [], user.id);

  return {
    ok: true,
    user,
    comercios: comerciosAutorizados,
  };
}

/**
 * Lista las experiencias del comercio seleccionado (solo si pertenece al usuario).
 */
export async function listarExperienciasComercio(supabase, { comercio, userId }) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId);
  if (!acceso.ok) return acceso;

  const { data, error } = await supabase
    .from("experiencias")
    .select(EXPERIENCIAS_COLUMNAS)
    .eq("comercio_id", comercio.id)
    .order("created_at", { ascending: false });

  if (error) {
    return {
      ok: false,
      error: clasificarErrorExperiencias(error, "listar"),
    };
  }

  return {
    ok: true,
    experiencias: (data || []).map(normalizarExperiencia).filter(Boolean),
  };
}

/**
 * Crea una nueva experiencia en estado borrador (`activo: false`).
 */
export async function crearExperiencia(
  supabase,
  { comercio, userId, titulo, descripcion, costo_estimado }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId);
  if (!acceso.ok) return acceso;

  const validacion = validarDatosExperiencia({ titulo, descripcion, costo_estimado });
  if (!validacion.valido) {
    return {
      ok: false,
      erroresValidacion: validacion.errores,
      error: {
        tipo: "validacion",
        esErrorAutorizacion: false,
        codigo: null,
        mensaje: validacion.mensaje,
      },
    };
  }

  const payload = {
    comercio_id: comercio.id,
    titulo: validacion.datos.titulo,
    descripcion: validacion.datos.descripcion,
    costo_estimado: validacion.datos.costo_estimado,
    activo: false,
  };

  const { data, error } = await supabase
    .from("experiencias")
    .insert([payload])
    .select(EXPERIENCIAS_COLUMNAS)
    .single();

  if (error) {
    return {
      ok: false,
      error: clasificarErrorExperiencias(error, "crear"),
    };
  }

  return {
    ok: true,
    experiencia: normalizarExperiencia(data),
  };
}

/**
 * Edita titulo, descripcion y costo_estimado de una experiencia existente del comercio.
 * No altera `activo` ni permite cambiar `comercio_id`.
 */
export async function editarExperiencia(
  supabase,
  { comercio, userId, experienciaId, titulo, descripcion, costo_estimado }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId);
  if (!acceso.ok) return acceso;

  if (!esUuidValido(experienciaId)) {
    return {
      ok: false,
      error: {
        tipo: "validacion",
        esErrorAutorizacion: false,
        codigo: null,
        mensaje: "El identificador de la experiencia no es válido.",
      },
    };
  }

  const validacion = validarDatosExperiencia({ titulo, descripcion, costo_estimado });
  if (!validacion.valido) {
    return {
      ok: false,
      erroresValidacion: validacion.errores,
      error: {
        tipo: "validacion",
        esErrorAutorizacion: false,
        codigo: null,
        mensaje: validacion.mensaje,
      },
    };
  }

  const cambios = {
    titulo: validacion.datos.titulo,
    descripcion: validacion.datos.descripcion,
    costo_estimado: validacion.datos.costo_estimado,
  };

  const { data, error } = await supabase
    .from("experiencias")
    .update(cambios)
    .eq("id", experienciaId)
    .eq("comercio_id", comercio.id)
    .select(EXPERIENCIAS_COLUMNAS)
    .maybeSingle();

  if (error) {
    return {
      ok: false,
      error: clasificarErrorExperiencias(error, "editar"),
    };
  }

  if (!data) {
    return {
      ok: false,
      error: clasificarErrorExperiencias({ code: "PGRST116" }, "editar"),
    };
  }

  return {
    ok: true,
    experiencia: normalizarExperiencia(data),
  };
}

/**
 * Publica (`activo: true`) o desactiva (`activo: false`) una experiencia del comercio.
 * Se prefiere desactivar antes que eliminar fisicamente.
 */
export async function cambiarEstadoExperiencia(
  supabase,
  { comercio, userId, experienciaId, activo }
) {
  if (!supabase) return errorClienteNoDisponible();

  const acceso = verificarAccesoComercio(comercio, userId);
  if (!acceso.ok) return acceso;

  if (!esUuidValido(experienciaId) || typeof activo !== "boolean") {
    return {
      ok: false,
      error: {
        tipo: "validacion",
        esErrorAutorizacion: false,
        codigo: null,
        mensaje: "Los parámetros para cambiar el estado de la experiencia no son válidos.",
      },
    };
  }

  const operacion = activo ? "publicar" : "desactivar";

  const { data, error } = await supabase
    .from("experiencias")
    .update({ activo })
    .eq("id", experienciaId)
    .eq("comercio_id", comercio.id)
    .select(EXPERIENCIAS_COLUMNAS)
    .maybeSingle();

  if (error) {
    return {
      ok: false,
      error: clasificarErrorExperiencias(error, operacion),
    };
  }

  if (!data) {
    return {
      ok: false,
      error: clasificarErrorExperiencias({ code: "PGRST116" }, operacion),
    };
  }

  return {
    ok: true,
    experiencia: normalizarExperiencia(data),
  };
}

export async function publicarExperiencia(supabase, { comercio, userId, experienciaId }) {
  return cambiarEstadoExperiencia(supabase, {
    comercio,
    userId,
    experienciaId,
    activo: true,
  });
}

export async function desactivarExperiencia(supabase, { comercio, userId, experienciaId }) {
  return cambiarEstadoExperiencia(supabase, {
    comercio,
    userId,
    experienciaId,
    activo: false,
  });
}
