import { createClient } from "@supabase/supabase-js";
import { esUuidValido, evaluarPropiedadComercio } from "./afiliacion-estado";

export class SupabaseAdminConfigError extends Error {
  constructor(message) {
    super(message);
    this.name = "SupabaseAdminConfigError";
  }
}

/**
 * Crea un cliente de servidor de Supabase usando exclusivamente `SUPABASE_SERVICE_ROLE_KEY`.
 * Nunca usa `NEXT_PUBLIC_SUPABASE_ANON_KEY` como fallback.
 */
export function crearClienteSupabaseAdmin() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL || process.env.SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

  if (!url || !serviceRoleKey) {
    throw new SupabaseAdminConfigError(
      "Credenciales de servidor de Supabase (service_role) no configuradas."
    );
  }

  return createClient(url, serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  });
}

/**
 * Consulta un comercio por ID mediante `service_role` y valida su propiedad comercial
 * sin asumir equivalencia entre `auth_id` y `usuario_id`.
 */
export async function obtenerComercioAutorizado({
  supabaseAdmin,
  comercioId,
  userId,
}) {
  if (!esUuidValido(comercioId)) {
    return {
      ok: false,
      status: 400,
      error: "Identificador de comercio inválido.",
      comercio: null,
      motivo: "uuid_invalido",
    };
  }

  const { data: comercio, error } = await supabaseAdmin
    .from("comercios")
    .select("id, nombre, activo, auth_id, usuario_id, afiliacion_inicio_at, afiliacion_vigente_hasta")
    .eq("id", comercioId)
    .maybeSingle();

  if (error) {
    return {
      ok: false,
      status: 500,
      error: "No se pudo validar el comercio en el servidor.",
      comercio: null,
      motivo: "error_supabase",
    };
  }

  if (!comercio) {
    return {
      ok: false,
      status: 404,
      error: "Comercio no encontrado.",
      comercio: null,
      motivo: "no_encontrado",
    };
  }

  const evaluacion = evaluarPropiedadComercio(comercio, userId);
  if (!evaluacion.autorizado) {
    return {
      ok: false,
      status: 403,
      error:
        evaluacion.motivo === "conflicto_propiedad"
          ? "La propiedad del comercio presenta un conflicto y requiere revisión administrativa."
          : "No tienes permisos sobre este comercio.",
      comercio: null,
      motivo: evaluacion.motivo,
    };
  }

  return {
    ok: true,
    status: 200,
    error: null,
    comercio,
    motivo: evaluacion.motivo,
  };
}
