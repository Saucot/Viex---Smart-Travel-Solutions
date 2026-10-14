import { createClient } from "npm:@supabase/supabase-js@2";

const jsonHeaders = { "Content-Type": "application/json" };

function jsonResponse(body: Record<string, unknown>, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: jsonHeaders,
  });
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
      return jsonResponse({ error: "Error al consultar el proveedor de IA" }, 502);
    }

    const textoJson =
      geminiJson.steps
        ?.find((step: any) => step.type === "model_output")
        ?.content?.find((item: any) => item.type === "text")
        ?.text;

    if (!textoJson) {
      console.error("Gemini no devolvió contenido JSON", geminiJson);
      return jsonResponse({ error: "La respuesta de IA no contiene un itinerario válido" }, 502);
    }

    let itinerarioGenerado: unknown;
    try {
      itinerarioGenerado = JSON.parse(textoJson);
    } catch (error) {
      console.error("Gemini devolvió JSON inválido", error);
      return jsonResponse({ error: "La respuesta de IA no contiene JSON válido" }, 502);
    }

    const { error: errorUpdate } = await supabase
      .from("itinerarios")
      .update({
        itinerario_generado: itinerarioGenerado,
        modelo_ia: "gemini-3.5-flash-lite",
        generado_at: new Date().toISOString(),
        estado: "generado",
      })
      .eq("id", itinerario_id);

    if (errorUpdate) {
      console.error("No se pudo guardar el itinerario generado", errorUpdate);
      return jsonResponse({ error: "No se pudo guardar el itinerario generado" }, 500);
    }

    return jsonResponse({
        mensaje: "Itinerario generado y guardado correctamente",
        itinerario_id,
        itinerario_generado: itinerarioGenerado,
      }, 200);
  } catch (error) {
    console.error("Error interno de generar-itinerarios", error);
    return jsonResponse({ error: "Error interno" }, 500);
  }
});
