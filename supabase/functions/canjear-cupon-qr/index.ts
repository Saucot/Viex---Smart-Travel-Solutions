import { createClient } from "npm:@supabase/supabase-js@2";

const jsonHeaders = { "Content-Type": "application/json" };

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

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

    const usuarioId =
      isRecord(body) && typeof body.usuario_id === "string"
        ? body.usuario_id.trim()
        : "";

    if (!codigoQr) {
      return jsonResponse({ error: "codigo_qr es obligatorio" }, 400);
    }

    if (!uuidPattern.test(usuarioId)) {
      return jsonResponse(
        { error: "usuario_id debe ser un UUID válido" },
        400,
      );
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: comercio, error: comercioError } = await supabase
      .from("comercios")
      .select("id, nombre")
      .eq("auth_id", user.id)
      .eq("activo", true)
      .maybeSingle();

    if (comercioError) {
      console.error("Error al consultar el comercio", comercioError);
      return jsonResponse(
        { error: "No se pudo validar el comercio autorizado" },
        500,
      );
    }

    if (!comercio) {
      return jsonResponse(
        { error: "La cuenta no está autorizada para canjear cupones" },
        403,
      );
    }

    const { data: usuario, error: usuarioError } = await supabase
      .from("usuarios")
      .select("id")
      .eq("id", usuarioId)
      .maybeSingle();

    if (usuarioError) {
      console.error("Error al consultar el usuario", usuarioError);
      return jsonResponse(
        { error: "No se pudo consultar el usuario" },
        500,
      );
    }

    if (!usuario) {
      return jsonResponse({ error: "Usuario no encontrado" }, 404);
    }

    const { data: cupon, error: cuponError } = await supabase
      .from("cupones")
      .select(
        "id, comercio_id, titulo, descripcion, fecha_inicio, fecha_expiracion, activo",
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

    if (cupon.comercio_id !== comercio.id) {
      return jsonResponse(
        { error: "El cupón no pertenece a este comercio" },
        403,
      );
    }

    if (!cupon.activo) {
      return jsonResponse({
        estado: "inactivo",
        cupon_id: cupon.id,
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
        mensaje: "El cupón todavía no está vigente",
      });
    }

    if (expiracion !== undefined && ahora > expiracion) {
      return jsonResponse({
        estado: "expirado",
        cupon_id: cupon.id,
        mensaje: "El cupón ya expiró",
      });
    }

    const { data: canje, error: insertError } = await supabase
      .from("canjes_cupones")
      .insert({
        cupon_id: cupon.id,
        usuario_id: usuario.id,
      })
      .select("id, canjeado_at")
      .maybeSingle();

      if (insertError) {
        if (insertError.code === "23505") {
          return jsonResponse({
            estado: "ya_utilizado",
            cupon_id: cupon.id,
            mensaje: "El usuario ya utilizó este cupón",
          });
        }

        console.error("Error al registrar el canje", insertError);
        return jsonResponse(
          { error: "No se pudo registrar el canje" },
          500,
        );
      }

      if (!canje) {
        console.error("El canje no devolvió un registro confirmado");
        return jsonResponse(
          { error: "No se pudo confirmar el canje" },
          500,
        );
      }

    return jsonResponse({
      estado: "canjeado",
      cupon_id: cupon.id,
      usuario_id: usuario.id,
      canje_id: canje.id,
      canjeado_at: canje.canjeado_at,
      mensaje: "Cupón canjeado correctamente",
    });
  } catch (error) {
    console.error("Error interno al canjear cupón", error);
    return jsonResponse({ error: "Error interno del servidor" }, 500);
  }
});