import { createClient } from "npm:@supabase/supabase-js@2";

function json(body: Record<string, unknown>, status: number) {
  return Response.json(body, { status });
}

function errorResponse(status: number, code: string, message: string) {
  return json({ ok: false, code, message }, status);
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const resultStatuses: Record<string, number> = {
  ANSWER_INCORRECT: 200,
  ANSWER_INVALID: 400,
  USER_PROFILE_NOT_FOUND: 403,
  MISSION_NOT_FOUND: 404,
  MISSION_LOCKED: 409,
  ATTEMPT_LIMIT_REACHED: 409,
  MISSION_CONFIGURATION_ERROR: 500,
};

export async function handler(req: Request): Promise<Response> {
  if (req.method !== "POST") {
    return errorResponse(405, "METHOD_NOT_ALLOWED", "Usa el método POST");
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

    if (authError || !user) {
      if (authError && (authError.status ?? 0) >= 500) {
        return errorResponse(
          503,
          "AUTH_UNAVAILABLE",
          "No se pudo verificar la sesión",
        );
      }
      return errorResponse(401, "SESSION_INVALID", "La sesión no es válida");
    }

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return errorResponse(400, "INVALID_REQUEST", "El cuerpo debe ser JSON");
    }

    if (typeof body !== "object" || body === null || Array.isArray(body)) {
      return errorResponse(400, "INVALID_REQUEST", "El cuerpo debe ser un objeto");
    }

    const { mision_id, respuesta } = body as Record<string, unknown>;
    if (typeof mision_id !== "string" || !uuidPattern.test(mision_id)) {
      return errorResponse(400, "INVALID_REQUEST", "mision_id debe ser un UUID");
    }
    if (typeof respuesta !== "string" || !respuesta.trim()) {
      return errorResponse(400, "ANSWER_INVALID", "Escribe una respuesta");
    }

    const backend = createClient(url, serviceRoleKey, options);
    const { data, error } = await backend.rpc("completar_mision_atomica", {
      p_auth_user_id: user.id,
      p_mision_id: mision_id,
      p_respuesta: respuesta,
    });

    if (error || !data || typeof data.code !== "string") {
      console.error("Falló completar_mision_atomica", error?.code);
      return errorResponse(500, "INTERNAL_ERROR", "No se pudo procesar la respuesta");
    }

    const status = data.ok === true ? 200 : resultStatuses[data.code] ?? 500;
    return json(data, status);
  } catch {
    return errorResponse(500, "INTERNAL_ERROR", "No se pudo procesar la solicitud");
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}