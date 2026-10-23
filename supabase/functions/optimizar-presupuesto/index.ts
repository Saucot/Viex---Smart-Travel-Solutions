import { createClient } from "npm:@supabase/supabase-js@2";

const jsonHeaders = { "Content-Type": "application/json" };
const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: jsonHeaders,
  });
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

type Activity = {
  actividad_id: string;
  nombre: string;
  costo_estimado: number;
  protegida: boolean;
};

type Simulation = {
  simulacion: true;
  presupuesto_maximo: number;
  costo_original: number;
  costo_ajustado: number;
  ahorro: number;
  dentro_del_presupuesto: boolean;
  transporte_incluido: false;
  actividades_conservadas: Activity[];
  actividades_retiradas: Array<Activity & { motivo: string }>;
  actividades_sugeridas: Activity[];
  advertencias: string[];
};

export function readActivities(generated: unknown): Activity[] {
  if (!isRecord(generated) || !Array.isArray(generated.dias)) {
    throw new Error("El itinerario generado no contiene días válidos");
  }

  const activities: Activity[] = [];
  const usedIds = new Set<string>();

  for (const day of generated.dias) {
    if (!isRecord(day) || !Array.isArray(day.actividades)) {
      throw new Error("Un día no contiene actividades válidas");
    }

    const dayNumber =
      typeof day.dia === "number" && Number.isInteger(day.dia)
        ? day.dia
        : activities.length + 1;

    day.actividades.forEach((rawActivity, activityIndex) => {
      if (!isRecord(rawActivity)) {
        throw new Error("Una actividad no es un objeto válido");
      }

      const name = typeof rawActivity.nombre === "string"
        ? rawActivity.nombre.trim()
        : "";

      if (!name) {
        throw new Error("Una actividad no tiene nombre");
      }

      const rawCost = rawActivity.costo_estimado;
      const cost = typeof rawCost === "number"
        ? rawCost
        : Number(rawCost ?? 0);

      if (!Number.isFinite(cost) || cost < 0) {
        throw new Error(`Costo inválido en la actividad "${name}"`);
      }

      const explicitId =
        typeof rawActivity.actividad_id === "string"
          ? rawActivity.actividad_id.trim()
          : typeof rawActivity.id === "string"
            ? rawActivity.id.trim()
            : "";

      const activityId = explicitId ||
        `dia-${dayNumber}-actividad-${activityIndex + 1}`;

      if (usedIds.has(activityId)) {
        throw new Error(`La actividad "${activityId}" está repetida`);
      }

      usedIds.add(activityId);

      activities.push({
        actividad_id: activityId,
        nombre: name,
        costo_estimado: cost,
        protegida:
          rawActivity.protegida === true ||
          rawActivity.protected === true,
      });
    });
  }

  if (activities.length === 0) {
    throw new Error("El itinerario no contiene actividades");
  }

  return activities;
}

export function simulateBudget(
  activities: Activity[],
  budget: number,
): Simulation {
  const originalCost = activities.reduce(
    (total, activity) => total + activity.costo_estimado,
    0,
  );

  let remainingCost = originalCost;
  const conserved = [...activities];
  const removed: Array<Activity & { motivo: string }> = [];

  const optionalByCost = activities
    .filter((activity) => !activity.protegida)
    .sort((a, b) => b.costo_estimado - a.costo_estimado);

  for (const activity of optionalByCost) {
    if (remainingCost <= budget) break;

    remainingCost -= activity.costo_estimado;

    const index = conserved.findIndex(
      (item) => item.actividad_id === activity.actividad_id,
    );

    if (index >= 0) conserved.splice(index, 1);

    removed.push({
      ...activity,
      motivo: "Actividad opcional retirada para respetar el presupuesto",
    });
  }

  const warnings: string[] = [];

  if (remainingCost > budget) {
    warnings.push(
      "El presupuesto no alcanza para conservar todas las actividades protegidas.",
    );
  }

  if (activities.some((activity) => activity.costo_estimado === 0)) {
    warnings.push(
      "Una o más actividades no tienen costo registrado; se contabilizaron como 0.",
    );
  }

  return {
    simulacion: true,
    presupuesto_maximo: budget,
    costo_original: Number(originalCost.toFixed(2)),
    costo_ajustado: Number(Math.max(remainingCost, 0).toFixed(2)),
    ahorro: Number(Math.max(originalCost - remainingCost, 0).toFixed(2)),
    dentro_del_presupuesto: remainingCost <= budget,
    transporte_incluido: false,
    actividades_conservadas: conserved,
    actividades_retiradas: removed,
    actividades_sugeridas: [],
    advertencias: warnings,
  };
}

export async function handler(req: Request) {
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
      console.error("Falta configuración requerida de la Edge Function");
      return jsonResponse({ error: "Configuración incompleta del servidor" }, 500);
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

    if (!isRecord(body)) {
      return jsonResponse({ error: "El cuerpo debe ser un objeto JSON" }, 400);
    }

    const itineraryId = body.itinerario_id;
    const requestedBudget = body.presupuesto_maximo;

    if (
      typeof itineraryId !== "string" ||
      !uuidPattern.test(itineraryId)
    ) {
      return jsonResponse({
        error: "itinerario_id debe ser un UUID válido",
      }, 400);
    }

    if (
      typeof requestedBudget !== "number" ||
      !Number.isFinite(requestedBudget) ||
      requestedBudget < 0
    ) {
      return jsonResponse({
        error: "presupuesto_maximo debe ser un número mayor o igual a 0",
      }, 400);
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: profile, error: profileError } = await supabase
      .from("usuarios")
      .select("id")
      .eq("auth_id", user.id)
      .single();

    if (profileError || !profile) {
      return jsonResponse({ error: "Usuario no autorizado" }, 403);
    }

    const { data: itinerary, error: itineraryError } = await supabase
      .from("itinerarios")
      .select("id, usuario_id, itinerario_generado")
      .eq("id", itineraryId)
      .eq("usuario_id", profile.id)
      .single();

    if (itineraryError || !itinerary) {
      return jsonResponse({ error: "Itinerario no encontrado" }, 404);
    }

    if (!itinerary.itinerario_generado) {
      return jsonResponse({
        error: "El itinerario todavía no tiene actividades generadas",
      }, 422);
    }

    const activities = readActivities(itinerary.itinerario_generado);
    const simulation = simulateBudget(activities, requestedBudget);

    return jsonResponse({
      itinerario_id: itinerary.id,
      ...simulation,
      mensaje: "Simulación generada; el itinerario original no fue modificado",
    });
  } catch (error) {
    console.error("Error en optimizar-presupuesto:", error);

    return jsonResponse({
      error: error instanceof Error
        ? error.message
        : "Error interno del servidor",
    }, 500);
  }
}

Deno.serve(handler);