import { createClient } from "npm:@supabase/supabase-js@2";

Deno.serve(async (req) => {
  try {
    const { itinerario_id } = await req.json();

    if (!itinerario_id) {
      return new Response(
        JSON.stringify({ error: "Falta itinerario_id" }),
        {
          status: 400,
          headers: { "Content-Type": "application/json" },
        }
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const geminiKey = Deno.env.get("GEMINI_API_KEY")!;

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: itinerario, error: errorConsulta } = await supabase
      .from("itinerarios")
      .select("*")
      .eq("id", itinerario_id)
      .single();

    if (errorConsulta || !itinerario) {
      return new Response(
        JSON.stringify({ error: "Itinerario no encontrado" }),
        {
          status: 404,
          headers: { "Content-Type": "application/json" },
        }
      );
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
      return new Response(
        JSON.stringify({
          error: "Error al consultar Gemini",
          detalle: geminiJson,
        }),
        {
          status: 500,
          headers: { "Content-Type": "application/json" },
        }
      );
    }

    const textoJson =
      geminiJson.steps
        ?.find((step: any) => step.type === "model_output")
        ?.content?.find((item: any) => item.type === "text")
        ?.text;

    if (!textoJson) {
      return new Response(
        JSON.stringify({
          error: "Gemini no devolvió contenido JSON",
        }),
        {
          status: 500,
          headers: { "Content-Type": "application/json" },
        }
      );
    }

    const itinerarioGenerado = JSON.parse(textoJson);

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
      return new Response(
        JSON.stringify({
          error: "Gemini respondió, pero no se pudo guardar",
          detalle: errorUpdate.message,
        }),
        {
          status: 500,
          headers: { "Content-Type": "application/json" },
        }
      );
    }

    return new Response(
      JSON.stringify({
        mensaje: "Itinerario generado y guardado correctamente",
        itinerario_id,
        itinerario_generado: itinerarioGenerado,
      }),
      {
        status: 200,
        headers: { "Content-Type": "application/json" },
      }
    );
  } catch (error) {
    return new Response(
      JSON.stringify({
        error: "Error interno",
        detalle: String(error),
      }),
      {
        status: 500,
        headers: { "Content-Type": "application/json" },
      }
    );
  }
});