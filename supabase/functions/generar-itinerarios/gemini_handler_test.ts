import { handler } from "./index.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

const itineraryId = "f9200000-0000-4000-8000-000000000001";
const profileId = "f9200000-0000-4000-8000-000000000002";
const authId = "f9200000-0000-4000-8000-000000000003";
const generated = {
  destino: "Torreón, Coahuila",
  presupuesto_maximo: 1500,
  dias: [{
    dia: 1,
    actividades: [{
      nombre: "Museo de prueba",
      categoria: "cultura",
      costo_estimado: 120,
      descripcion: "Visita de prueba",
      ubicacion: { nombre_lugar: "Museo de prueba", direccion: "Centro" },
    }],
  }],
  costo_total_estimado: 120,
};

for (
  const scenario of ["recupera", "agotado", "red", "destino_distinto"] as const
) {
  Deno.test(`handler: ${scenario} conserva el estado y confirma el resultado correcto`, async () => {
    const originalFetch = globalThis.fetch;
    const originalError = console.error;
    const environment = {
      SUPABASE_URL: "https://supabase.example.test",
      SUPABASE_ANON_KEY: "test-anon-key",
      SUPABASE_SERVICE_ROLE_KEY: "test-service-key",
      GEMINI_API_KEY: "test-gemini-key",
    };
    const savedEnvironment = new Map<string, string | undefined>();
    let state = "planeado";
    let providerCalls = 0;
    let saved = 0;
    let reset = 0;
    const loggedErrors: unknown[][] = [];
    const errors = new Set<string>();

    try {
      for (const [name, value] of Object.entries(environment)) {
        savedEnvironment.set(name, Deno.env.get(name));
        Deno.env.set(name, value);
      }
      console.error = (...args: unknown[]) => {
        loggedErrors.push(args);
      };
      globalThis.fetch = async (input, init) => {
        const url = new URL(
          input instanceof Request ? input.url : String(input),
        );
        const method = init?.method ?? "GET";
        if (url.hostname === "generativelanguage.googleapis.com") {
          providerCalls++;
          const requestBody = JSON.parse(String(init?.body));
          const allowedDestinations = requestBody.response_format?.schema
            ?.properties?.destino?.enum;
          assert(
            Array.isArray(allowedDestinations) &&
              allowedDestinations.length === 1 &&
              allowedDestinations[0] === generated.destino,
            "El esquema no limita el destino al solicitado",
          );
          assert(
            requestBody.input.includes(JSON.stringify(generated.destino)),
            "El prompt no pide conservar el destino completo",
          );
          if (scenario === "red") {
            throw new TypeError("simulated network failure");
          }
          if (scenario === "agotado" || providerCalls === 1) {
            return Response.json({ error: { code: "service_unavailable" } }, {
              status: 503,
            });
          }
          return Response.json({
            steps: [{
              type: "model_output",
              content: [{
                type: "text",
                text: JSON.stringify(
                  scenario === "destino_distinto"
                    ? { ...generated, destino: "Lerdo" }
                    : generated,
                ),
              }],
            }],
          });
        }
        if (url.hostname !== "supabase.example.test") {
          throw new Error(`Petición de prueba inesperada: ${url.hostname}`);
        }
        if (url.pathname === "/auth/v1/user") {
          return Response.json({
            id: authId,
            email: "handler-test@example.com",
          });
        }
        if (url.pathname === "/rest/v1/usuarios") {
          assert(
            url.searchParams.get("auth_id") === `eq.${authId}`,
            "Se resolvió otro usuario",
          );
          return Response.json({ id: profileId });
        }
        if (url.pathname === "/rest/v1/itinerarios" && method === "GET") {
          assert(
            url.searchParams.get("usuario_id") === `eq.${profileId}`,
            "Consulta sin propietario",
          );
          return Response.json({
            id: itineraryId,
            usuario_id: profileId,
            estado: state,
            destino: "Torreón, Coahuila",
            presupuesto: 1500,
            fecha_inicio: "2026-11-27",
            fecha_fin: "2026-11-27",
            preferencias: {},
          });
        }
        if (url.pathname === "/rest/v1/itinerarios" && method === "PATCH") {
          assert(
            url.searchParams.get("id") === `eq.${itineraryId}`,
            "Se actualizó otro itinerario",
          );
          const body = JSON.parse(String(init?.body));
          if (body.estado === "generando") {
            assert(state === "planeado", "Se duplicó la reserva de generación");
            state = "generando";
            return Response.json([{ id: itineraryId }]);
          }
          if (body.estado === "generado") {
            saved++;
            assert(
              JSON.stringify(body.itinerario_generado) ===
                JSON.stringify(generated),
              "Cambió el JSON",
            );
          } else if (body.estado === "planeado") {
            reset++;
          } else {
            throw new Error("Actualización de estado inesperada");
          }
          state = body.estado;
          return new Response(null, { status: 204 });
        }
        errors.add(`${method} ${url.pathname}`);
        throw new Error("Petición de prueba no implementada");
      };

      const response = await handler(
        new Request("https://functions.example.test/generar-itinerarios", {
          method: "POST",
          headers: {
            Authorization: "Bearer test-access-token",
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ itinerario_id: itineraryId }),
        }),
      );
      const body = await response.json();
      assert(errors.size === 0, "El manejador realizó peticiones inesperadas");

      if (scenario === "recupera") {
        assert(
          response.status === 200 && state === "generado",
          "No se recuperó del 503",
        );
        assert(
          providerCalls === 2 && saved === 1 && reset === 0,
          "Escrituras o intentos incorrectos",
        );
        assert(
          JSON.stringify(body.itinerario_generado) ===
            JSON.stringify(generated),
          "Respuesta incorrecta",
        );
      } else {
        assert(
          response.status === (scenario === "red" ? 500 : 502),
          "Estado HTTP incorrecto",
        );
        assert(
          state === "planeado" && saved === 0 && reset === 1,
          "No se restauró el borrador",
        );
        const expectedCalls = { agotado: 3, red: 1, destino_distinto: 2 };
        assert(
          providerCalls === expectedCalls[scenario],
          "Intentos incorrectos",
        );
        if (scenario === "destino_distinto") {
          assert(
            body.error === "La respuesta de IA no cumple el contrato esperado",
            "Se perdió el rechazo del destino incorrecto",
          );
        }
        assert(
          loggedErrors.length > 0 && !body.itinerario_generado,
          "Se informó éxito ante un fallo",
        );
      }
    } finally {
      globalThis.fetch = originalFetch;
      console.error = originalError;
      for (const [name, value] of savedEnvironment) {
        if (value === undefined) Deno.env.delete(name);
        else Deno.env.set(name, value);
      }
    }
  });
}
