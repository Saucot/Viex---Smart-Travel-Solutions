import { createClient } from "npm:@supabase/supabase-js@2";

const jsonHeaders = { "Content-Type": "application/json" };

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
) {
  return new Response(JSON.stringify(body), {
    status,
    headers: jsonHeaders,
  });
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return jsonResponse({ error: "Método no permitido" }, 405);
  }

  try {
    const authorization = req.headers.get("Authorization");
    const bearerToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];

    if (!bearerToken) {
      return jsonResponse({ error: "Autenticación requerida" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");

    if (!supabaseUrl || !serviceRoleKey || !supabaseAnonKey) {
      return jsonResponse(
        { error: "Configuración incompleta del servidor" },
        500,
      );
    }

    const authClient = createClient(supabaseUrl, supabaseAnonKey);
    const {
      data: { user },
      error: authError,
    } = await authClient.auth.getUser(bearerToken);

    if (authError || !user) {
      return jsonResponse({ error: "Sesión no válida" }, 401);
    }

    let body: unknown;

    try {
      body = await req.json();
    } catch {
      return jsonResponse({ error: "El cuerpo debe ser JSON válido" }, 400);
    }

    const codigoQr =
      isRecord(body) && typeof body.codigo_qr === "string"
        ? body.codigo_qr.trim()
        : "";

    if (!codigoQr) {
      return jsonResponse(
        { error: "codigo_qr es obligatorio" },
        400,
      );
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: perfil, error: perfilError } = await supabase
      .from("usuarios")
      .select("id")
      .eq("auth_id", user.id)
      .maybeSingle();

    if (perfilError) {
      console.error("Error al consultar el perfil", perfilError);
      return jsonResponse({ error: "No se pudo consultar el perfil" }, 500);
    }

    if (!perfil) {
      return jsonResponse({ error: "Usuario no autorizado" }, 403);
    }

    const { data: cupon, error: cuponError } = await supabase
      .from("cupones")
      .select(
        "id, comercio_id, titulo, descripcion, codigo_qr, fecha_inicio, fecha_expiracion, activo",
      )
      .eq("codigo_qr", codigoQr)
      .maybeSingle();

    if (cuponError) {
      console.error("Error al consultar el cupón", cuponError);
      return jsonResponse({ error: "No se pudo consultar el cupón" }, 500);
    }

    if (!cupon) {
      return jsonResponse({
        estado: "invalido",
        mensaje: "El cupón no existe",
      });
    }

    if (!cupon.activo) {
      return jsonResponse({
        estado: "inactivo",
        cupon_id: cupon.id,
        titulo: cupon.titulo,
        mensaje: "El cupón está inactivo",
      });
    }

    const ahora = Date.now();
    const inicio = new Date(cupon.fecha_inicio).getTime();
    const expiracion = cupon.fecha_expiracion
      ? new Date(cupon.fecha_expiracion).getTime()
      : undefined;

    if (ahora < inicio) {
      return jsonResponse({
        estado: "invalido",
        cupon_id: cupon.id,
        titulo: cupon.titulo,
        mensaje: "El cupón todavía no está vigente",
      });
    }

    if (expiracion !== undefined && ahora > expiracion) {
      return jsonResponse({
        estado: "expirado",
        cupon_id: cupon.id,
        titulo: cupon.titulo,
        mensaje: "El cupón ya expiró",
      });
    }

    const { data: canje, error: canjeError } = await supabase
      .from("canjes_cupones")
      .select("id, canjeado_at")
      .eq("cupon_id", cupon.id)
      .eq("usuario_id", perfil.id)
      .maybeSingle();

    if (canjeError) {
      console.error("Error al consultar el historial del cupón", canjeError);
      return jsonResponse(
        { error: "No se pudo consultar el historial del cupón" },
        500,
      );
    }

    if (canje) {
      return jsonResponse({
        estado: "ya_utilizado",
        cupon_id: cupon.id,
        titulo: cupon.titulo,
        canjeado_at: canje.canjeado_at,
        mensaje: "El usuario ya utilizó este cupón",
      });
    }

    return jsonResponse({
      estado: "valido",
      cupon_id: cupon.id,
      comercio_id: cupon.comercio_id,
      titulo: cupon.titulo,
      descripcion: cupon.descripcion,
      fecha_expiracion: cupon.fecha_expiracion,
      mensaje: "El cupón es válido y todavía no ha sido utilizado",
    });
  } catch (error) {
    console.error("Error interno al validar cupón", error);
    return jsonResponse({ error: "Error interno del servidor" }, 500);
  }
});