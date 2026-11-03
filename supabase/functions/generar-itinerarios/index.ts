import { createClient } from "npm:@supabase/supabase-js@2";

const jsonHeaders = { "Content-Type": "application/json" };

function jsonResponse(body: Record<string, unknown>, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: jsonHeaders,
  });
}

type GeneratedItinerary = {
  destino: string;
  presupuesto_maximo: number;
  dias: Array<{
    dia: number;
    actividades: Array<{
      nombre: string;
      categoria: string;
      costo_estimado: number;
      descripcion: string;
      ubicacion: {
        nombre_lugar: string;
        direccion: string;
        latitud?: number | null;
        longitud?: number | null;
      };
    }>;
  }>;
  costo_total_estimado: number;
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export function isSuccessfulItineraryUpdate(
  updatedItinerary: unknown,
  errorUpdate: unknown,
): boolean {
  return !errorUpdate &&
    isRecord(updatedItinerary) &&
    typeof updatedItinerary.id === "string" &&
    updatedItinerary.id.length > 0;
}

type ItineraryPersistenceClient = {
  from(table: string): any;
};

export async function persistGeneratedItinerary(
  supabase: ItineraryPersistenceClient,
  itineraryId: string,
  profileId: string,
  generatedItinerary: GeneratedItinerary,
): Promise<{ ok: true } | { ok: false; error: unknown }> {
  try {
    const { data, error } = await supabase
      .from("itinerarios")
      .update({
        itinerario_generado: generatedItinerary,
        modelo_ia: "gemini-3.5-flash-lite",
        generado_at: new Date().toISOString(),
        estado: "generado",
      })
      .eq("id", itineraryId)
      .eq("usuario_id", profileId)
      .select("id")
      .maybeSingle();

    if (!isSuccessfulItineraryUpdate(data, error)) {
      return { ok: false, error };
    }

    return { ok: true };
  } catch (error) {
    return { ok: false, error };
  }
}

function normalizedText(value: string) {
  return value
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .trim()
    .toLowerCase();
}

function hasValidOptionalCoordinate(
  location: Record<string, unknown>,
  key: "latitud" | "longitud",
  minimum: number,
  maximum: number,
) {
  if (!(key in location) || location[key] === null || location[key] === undefined) {
    return true;
  }

  const value = location[key];
  return typeof value === "number" &&
    Number.isFinite(value) &&
    value >= minimum &&
    value <= maximum;
}

export function validateGeneratedItinerary(
  value: unknown,
  sourceItinerary: Record<string, any>,
): { ok: true; value: GeneratedItinerary } | { ok: false; reason: string } {
  if (!isRecord(value)) {
    return { ok: false, reason: "La respuesta no es un objeto" };
  }

  const { destino, presupuesto_maximo, dias, costo_total_estimado } = value;

  if (
    typeof destino !== "string" ||
    !destino.trim() ||
    typeof presupuesto_maximo !== "number" ||
    !Number.isFinite(presupuesto_maximo) ||
    presupuesto_maximo < 0 ||
    !Array.isArray(dias) ||
    dias.length === 0 ||
    typeof costo_total_estimado !== "number" ||
    !Number.isFinite(costo_total_estimado) ||
    costo_total_estimado < 0
  ) {
    return { ok: false, reason: "Faltan campos principales o tienen un tipo inválido" };
  }

  const requestedBudget = Number(sourceItinerary.presupuesto ?? 0);
  if (presupuesto_maximo > requestedBudget || costo_total_estimado > requestedBudget) {
    return { ok: false, reason: "El itinerario excede el presupuesto solicitado" };
  }

  if (normalizedText(destino) !== normalizedText(String(sourceItinerary.destino))) {
    return { ok: false, reason: "El destino no coincide con el itinerario solicitado" };
  }

  const startDate = sourceItinerary.fecha_inicio
    ? new Date(`${sourceItinerary.fecha_inicio}T00:00:00Z`)
    : undefined;
  const endDate = sourceItinerary.fecha_fin
    ? new Date(`${sourceItinerary.fecha_fin}T00:00:00Z`)
    : undefined;

  if (startDate && endDate && !Number.isNaN(startDate.valueOf()) && !Number.isNaN(endDate.valueOf())) {
    const expectedDayCount =
      Math.floor((endDate.valueOf() - startDate.valueOf()) / 86_400_000) + 1;

    if (expectedDayCount < 1 || dias.length !== expectedDayCount) {
      return { ok: false, reason: "La cantidad de días no coincide con las fechas" };
    }
  }

  let activityCostTotal = 0;
  const dayNumbers = new Set<number>();

  for (const day of dias) {
    if (!isRecord(day)) {
      return { ok: false, reason: "Los días no son válidos o están repetidos" };
    }

    const dayNumber = day.dia;
    if (
      typeof dayNumber !== "number" ||
      !Number.isInteger(dayNumber) ||
      dayNumber < 1 ||
      dayNumbers.has(dayNumber)
    ) {
      return { ok: false, reason: "Los días no son válidos o están repetidos" };
    }
    const expectedDayNumber = dayNumbers.size + 1;

    if (dayNumber !== expectedDayNumber) {
      return {
        ok: false,
        reason: "Los días deben estar numerados consecutivamente del 1 al N",
      };
    }

    dayNumbers.add(dayNumber);

    if (!Array.isArray(day.actividades) || day.actividades.length === 0) {
      return {
        ok: false,
        reason: "Cada día generado debe tener al menos una actividad",
      };
    }

    for (const activity of day.actividades) {
      if (!isRecord(activity)) {
        return { ok: false, reason: "Una actividad no es un objeto válido" };
      }

      const location = activity.ubicacion;
      if (
        typeof activity.nombre !== "string" ||
        !activity.nombre.trim() ||
        typeof activity.categoria !== "string" ||
        typeof activity.descripcion !== "string" ||
        typeof activity.costo_estimado !== "number" ||
        !Number.isFinite(activity.costo_estimado) ||
        activity.costo_estimado < 0 ||
        !isRecord(location) ||
        typeof location.nombre_lugar !== "string" ||
        !location.nombre_lugar.trim() ||
        typeof location.direccion !== "string" ||
        !location.direccion.trim() ||
        !hasValidOptionalCoordinate(location, "latitud", -90, 90) ||
        !hasValidOptionalCoordinate(location, "longitud", -180, 180)
      ) {
        return { ok: false, reason: "Una actividad no cumple el contrato JSON" };
      }

      activityCostTotal += activity.costo_estimado;
    }
  }

  if (Math.abs(activityCostTotal - costo_total_estimado) > 0.01) {
    return { ok: false, reason: "El costo total no coincide con las actividades" };
  }

  return {
    ok: true,
    value: value as unknown as GeneratedItinerary,
  };
}

export async function handler(req: Request) {
  if (req.method !== "POST") {
    return jsonResponse({ error: "Método no permitido" }, 405);
  }

  let resetGenerationState: (() => Promise<void>) | undefined;

  try {
    const authorization = req.headers.get("Authorization");
    const bearerToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];

    if (!bearerToken) {
      return jsonResponse({ error: "Autenticación requerida" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const geminiKey = Deno.env.get("GEMINI_API_KEY");

    if (!supabaseUrl || !serviceRoleKey || !supabaseAnonKey || !geminiKey) {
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

    let requestBody: unknown;
    try {
      requestBody = await req.json();
    } catch {
      return jsonResponse({ error: "El cuerpo debe ser JSON válido" }, 400);
    }

    const itinerario_id =
      typeof requestBody === "object" && requestBody !== null
        ? (requestBody as { itinerario_id?: unknown }).itinerario_id
        : undefined;

    const uuidPattern =
      /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

    if (typeof itinerario_id !== "string" || !uuidPattern.test(itinerario_id)) {
      return jsonResponse({ error: "itinerario_id debe ser un UUID válido" }, 400);
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: perfil, error: perfilError } = await supabase
      .from("usuarios")
      .select("id")
      .eq("auth_id", user.id)
      .single();

    if (perfilError || !perfil) {
      return jsonResponse({ error: "Usuario no autorizado" }, 403);
    }

    const { data: itinerario, error: errorConsulta } = await supabase
      .from("itinerarios")
      .select("*")
      .eq("id", itinerario_id)
      .eq("usuario_id", perfil.id)
      .single();

    if (errorConsulta || !itinerario) {
      return jsonResponse({ error: "Itinerario no encontrado" }, 404);
    }

    const previousStatus =
      typeof itinerario.estado === "string" ? itinerario.estado : "planeado";

    const { data: generationClaim, error: claimError } = await supabase
      .from("itinerarios")
      .update({ estado: "generando" })
      .eq("id", itinerario_id)
      .eq("usuario_id", perfil.id)
      .neq("estado", "generando")
      .select("id")
      .maybeSingle();

    if (claimError) {
      console.error("No se pudo reservar el itinerario para generación", claimError);
      return jsonResponse({ error: "No se pudo iniciar la generación" }, 500);
    }

    if (!generationClaim) {
      return jsonResponse(
        { error: "Ya existe una generación en curso para este itinerario" },
        409,
      );
    }

    let generationClaimed = true;
    resetGenerationState = async () => {
      if (!generationClaimed) return;

      const { error: resetError } = await supabase
        .from("itinerarios")
        .update({ estado: previousStatus })
        .eq("id", itinerario_id)
        .eq("estado", "generando");

      if (resetError) {
        console.error("No se pudo restaurar el estado del itinerario", resetError);
      }
      generationClaimed = false;
    };

    const prompt = `
Genera un itinerario turístico para ${itinerario.destino}.

Presupuesto máximo: ${itinerario.presupuesto} MXN.
Fecha de inicio: ${itinerario.fecha_inicio}.
Fecha de fin: ${itinerario.fecha_fin}.
Preferencias: ${JSON.stringify(itinerario.preferencias)}.

Respeta el presupuesto y genera actividades relacionadas con las preferencias.

Para cada actividad incluye también:
- nombre_lugar: nombre específico del lugar donde se realizará.
- direccion: dirección, zona o referencia suficiente para localizar el lugar posteriormente mediante Mapbox.

No inventes coordenadas. La latitud y longitud se obtendrán posteriormente mediante Mapbox.
`;

    const respuestaGemini = await fetch(
      "https://generativelanguage.googleapis.com/v1beta/interactions",
      {
        method: "POST",
        headers: {
          "x-goog-api-key": geminiKey,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          model: "gemini-3.5-flash-lite",
          input: prompt,
          response_format: {
            type: "text",
            mime_type: "application/json",
            schema: {
              type: "object",
              properties: {
                destino: {
                  type: "string",
                },

                presupuesto_maximo: {
                  type: "number",
                },

                dias: {
                  type: "array",
                  items: {
                    type: "object",
                    properties: {
                      dia: {
                        type: "integer",
                      },

                      actividades: {
                        type: "array",
                        items: {
                          type: "object",
                          properties: {
                            nombre: {
                              type: "string",
                            },

                            categoria: {
                              type: "string",
                            },

                            costo_estimado: {
                              type: "number",
                            },

                            descripcion: {
                              type: "string",
                            },

                            ubicacion: {
                              type: "object",
                              properties: {
                                nombre_lugar: {
                                  type: "string",
                                },

                                direccion: {
                                  type: "string",
                                },
                              },
                              required: [
                                "nombre_lugar",
                                "direccion",
                              ],
                            },
                          },

                          required: [
                            "nombre",
                            "categoria",
                            "costo_estimado",
                            "descripcion",
                            "ubicacion",
                          ],
                        },
                      },
                    },

                    required: [
                      "dia",
                      "actividades",
                    ],
                  },
                },

                costo_total_estimado: {
                  type: "number",
                },
              },

              required: [
                "destino",
                "presupuesto_maximo",
                "dias",
                "costo_total_estimado",
              ],
            },
          },
        }),
      }
    );

    const geminiJson = await respuestaGemini.json();

    if (!respuestaGemini.ok) {
      console.error("Error al consultar Gemini", {
        status: respuestaGemini.status,
        response: geminiJson,
      });
      await resetGenerationState();
      return jsonResponse({ error: "Error al consultar el proveedor de IA" }, 502);
    }

    const textoJson =
      geminiJson.steps
        ?.find((step: any) => step.type === "model_output")
        ?.content?.find((item: any) => item.type === "text")
        ?.text;

    if (!textoJson) {
      console.error("Gemini no devolvió contenido JSON", geminiJson);
      await resetGenerationState();
      return jsonResponse({ error: "La respuesta de IA no contiene un itinerario válido" }, 502);
    }

    let itinerarioGenerado: unknown;
    try {
      itinerarioGenerado = JSON.parse(textoJson);
    } catch (error) {
      console.error("Gemini devolvió JSON inválido", error);
      await resetGenerationState();
      return jsonResponse({ error: "La respuesta de IA no contiene JSON válido" }, 502);
    }

    const validation = validateGeneratedItinerary(itinerarioGenerado, itinerario);
    if (!validation.ok) {
      console.error("Itinerario generado rechazado", validation.reason);
      await resetGenerationState();
      return jsonResponse({ error: "La respuesta de IA no cumple el contrato esperado" }, 502);
    }
    const validatedItinerary = validation.value;
    itinerarioGenerado = validatedItinerary;

    const persistence = await persistGeneratedItinerary(
      supabase,
      itinerario_id,
      perfil.id,
      validatedItinerary,
    );

    if (!persistence.ok) {
      console.error("No se pudo guardar el itinerario generado", persistence.error);
      await resetGenerationState();
      return jsonResponse({ error: "No se pudo guardar el itinerario generado" }, 500);
    }

    generationClaimed = false;

    return jsonResponse({
        mensaje: "Itinerario generado y guardado correctamente",
        itinerario_id,
        itinerario_generado: itinerarioGenerado,
      }, 200);
  } catch (error) {
    console.error("Error interno de generar-itinerarios", error);
    await resetGenerationState?.();
    return jsonResponse({ error: "Error interno" }, 500);
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}
