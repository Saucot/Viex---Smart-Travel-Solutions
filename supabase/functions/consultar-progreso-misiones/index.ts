import { createClient } from "npm:@supabase/supabase-js@2";

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function errorResponse(status: number, code: string, message: string) {
  return Response.json({ ok: false, code, message }, { status });
}

export async function handler(req: Request): Promise<Response> {
  if (req.method !== "GET") {
    return errorResponse(405, "METHOD_NOT_ALLOWED", "Usa el método GET");
  }

  const token = req.headers.get("Authorization")
    ?.match(/^Bearer\s+(\S+)$/i)?.[1];

  if (!token) {
    return errorResponse(401, "SESSION_INVALID", "La sesión no es válida");
  }

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!url || !anonKey || !serviceRoleKey) {
    return errorResponse(500, "INTERNAL_ERROR", "Configuración incompleta");
  }

  try {
    const options = {
      auth: { persistSession: false, autoRefreshToken: false },
    };
    const authClient = createClient(url, anonKey, options);
    const { data: { user }, error: authError } =
      await authClient.auth.getUser(token);

    if (authError && (authError.status ?? 0) >= 500) {
      return errorResponse(
        503,
        "AUTH_UNAVAILABLE",
        "No se pudo verificar la sesión",
      );
    }
    if (authError || !user) {
      return errorResponse(401, "SESSION_INVALID", "La sesión no es válida");
    }

    const filters = new URL(req.url).searchParams.getAll("mision_id");
    const misionId = filters[0] ?? null;

    if (filters.length > 1 || (misionId !== null && !uuidPattern.test(misionId))) {
      return errorResponse(400, "INVALID_REQUEST", "mision_id debe ser un UUID");
    }

    const backend = createClient(url, serviceRoleKey, options);
    const { data, error } = await backend.rpc("consultar_progreso_misiones", {
      p_auth_user_id: user.id,
      p_mision_id: misionId,
    });

    if (error || !data) {
      console.error("Falló consultar_progreso_misiones", error?.code);
      return errorResponse(500, "INTERNAL_ERROR", "No se pudo consultar el progreso");
    }

    if (data.ok === true) return Response.json(data);

    if (data.code === "MISSION_NOT_FOUND") {
      return Response.json(data, { status: 404 });
    }
    if (data.code === "USER_PROFILE_NOT_FOUND") {
      return Response.json(data, { status: 403 });
    }

    return errorResponse(500, "INTERNAL_ERROR", "No se pudo consultar el progreso");
  } catch {
    return errorResponse(500, "INTERNAL_ERROR", "No se pudo procesar la solicitud");
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}