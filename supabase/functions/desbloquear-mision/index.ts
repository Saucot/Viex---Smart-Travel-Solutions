import { createClient } from "npm:@supabase/supabase-js@2";

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const utcTimestampPattern =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$/;

function errorResponse(status: number, code: string, message: string) {
  return Response.json({ ok: false, code, message }, { status });
}

function uncertain(message: string) {
  return errorResponse(422, "LOCATION_UNCERTAIN", message);
}

function inRange(
  value: unknown,
  min: number,
  max: number,
): value is number {
  return typeof value === "number" &&
    Number.isFinite(value) && value >= min && value <= max;
}

function distanceMeters(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number,
) {
  const radians = Math.PI / 180;
  const deltaLat = (lat2 - lat1) * radians;
  const deltaLon = (lon2 - lon1) * radians;
  const a = Math.sin(deltaLat / 2) ** 2 +
    Math.cos(lat1 * radians) * Math.cos(lat2 * radians) *
      Math.sin(deltaLon / 2) ** 2;

  return 2 * 6_371_000 * Math.asin(Math.sqrt(Math.min(1, Math.max(0, a))));
}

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

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return errorResponse(400, "INVALID_REQUEST", "El cuerpo debe ser JSON");
    }
    if (typeof body !== "object" || body === null || Array.isArray(body)) {
      return errorResponse(400, "INVALID_REQUEST", "El cuerpo debe ser un objeto");
    }

    const {
      mision_id,
      latitud,
      longitud,
      precision_horizontal,
      timestamp_lectura,
      ubicacion_precisa,
    } = body as Record<string, unknown>;

    if (typeof mision_id !== "string" || !uuidPattern.test(mision_id)) {
      return errorResponse(400, "INVALID_REQUEST", "mision_id debe ser un UUID");
    }
    if (!inRange(latitud, -90, 90) || !inRange(longitud, -180, 180)) {
      return errorResponse(400, "INVALID_LOCATION", "Las coordenadas no son válidas");
    }
    if (ubicacion_precisa !== undefined && typeof ubicacion_precisa !== "boolean") {
      return errorResponse(400, "INVALID_REQUEST", "ubicacion_precisa debe ser booleano");
    }
    if (typeof timestamp_lectura !== "string" ||
        !utcTimestampPattern.test(timestamp_lectura)) {
      return errorResponse(400, "INVALID_LOCATION", "Usa una fecha ISO en UTC");
    }

    const readingTime = new Date(timestamp_lectura);
    if (!Number.isFinite(readingTime.getTime()) ||
        readingTime.toISOString().slice(0, 19) !== timestamp_lectura.slice(0, 19)) {
      return errorResponse(400, "INVALID_LOCATION", "La fecha de lectura no es válida");
    }

    const backend = createClient(url, serviceRoleKey, options);
    const { data: mission, error: missionError } = await backend
      .from("misiones")
      .select(
        `latitud, longitud, radio_metros, precision_maxima_metros,
        antiguedad_maxima_segundos, requiere_ubicacion_precisa`,
      )
      .eq("id", mision_id)
      .eq("activo", true)
      .maybeSingle();

    if (missionError) {
      console.error("Falló la consulta de misión", missionError.code);
      return errorResponse(500, "INTERNAL_ERROR", "No se pudo consultar la misión");
    }
    if (!mission) {
      return errorResponse(404, "MISSION_NOT_FOUND", "La misión no está disponible");
    }

    if (mission.requiere_ubicacion_precisa && ubicacion_precisa !== true) {
      return uncertain("Activa la ubicación precisa e inténtalo de nuevo");
    }
    if (!inRange(precision_horizontal, 0, mission.precision_maxima_metros)) {
      return uncertain("La lectura no tiene suficiente precisión");
    }

    const ageMs = Date.now() - readingTime.getTime();
    if (ageMs < 0 || ageMs > mission.antiguedad_maxima_segundos * 1000) {
      return uncertain("Obtén una lectura de ubicación reciente");
    }

    const distance = distanceMeters(
      latitud,
      longitud,
      mission.latitud,
      mission.longitud,
    );
    if (distance - precision_horizontal > mission.radio_metros) {
      return errorResponse(422, "OUTSIDE_RADIUS", "Estás fuera del radio permitido");
    }
    if (distance + precision_horizontal > mission.radio_metros) {
      return uncertain("Acércate al punto de la misión e inténtalo de nuevo");
    }

    const { data, error } = await backend.rpc("desbloquear_mision_atomica", {
      p_auth_user_id: user.id,
      p_mision_id: mision_id,
    });

    if (error || !data || typeof data.code !== "string") {
      console.error("Falló desbloquear_mision_atomica", error?.code);
      return errorResponse(500, "INTERNAL_ERROR", "No se pudo desbloquear la misión");
    }

    if (data.ok === true) return Response.json(data);

    const status = data.code === "MISSION_NOT_FOUND"
      ? 404
      : data.code === "USER_PROFILE_NOT_FOUND"
      ? 403
      : 500;
    return Response.json(data, { status });
  } catch {
    return errorResponse(500, "INTERNAL_ERROR", "No se pudo procesar la solicitud");
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}
