import { fetchGeminiWithRetry } from "./gemini_retry.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

const url = "https://gemini.example.test/interactions";
const options: RequestInit = {
  method: "POST",
  headers: {
    "Content-Type": "application/json",
    "x-goog-api-key": "test-only",
  },
  body: JSON.stringify({ model: "test-model", input: "test" }),
};

Deno.test("un 503 seguido de éxito reenvía la misma petición y libera el error", async () => {
  const requests: RequestInit[] = [];
  const delays: number[] = [];
  let cancelled = 0;
  const success = Response.json({ ok: true });
  const fetchRequest: typeof fetch = (_input, init) => {
    requests.push(init!);
    return Promise.resolve(
      requests.length === 1
        ? new Response(
          new ReadableStream({
            cancel() {
              cancelled++;
            },
          }),
          { status: 503 },
        )
        : success,
    );
  };

  const result = await fetchGeminiWithRetry(
    url,
    options,
    fetchRequest,
    (delay) => {
      delays.push(delay);
      return Promise.resolve();
    },
  );

  assert(result === success && requests.length === 2, "No se recuperó del 503");
  assert(
    delays.length === 1 && delays[0] >= 2000 && delays[0] < 2500,
    "Espera incorrecta",
  );
  assert(cancelled === 1, "El cuerpo del 503 no se liberó");
  for (const request of requests) {
    assert(
      request.method === options.method && request.body === options.body,
      "Cambió la petición",
    );
    assert(
      new Headers(request.headers).get("x-goog-api-key") === "test-only",
      "Cambió la clave",
    );
    assert(request.signal instanceof AbortSignal, "Falta el límite de tiempo");
    assert(
      request.signal === requests[0].signal,
      "Se renovó indebidamente el plazo total",
    );
  }
});

Deno.test("tres 503 terminan con el último error y dos esperas crecientes", async () => {
  let calls = 0;
  const delays: number[] = [];
  const last = Response.json({ error: { code: "service_unavailable" } }, {
    status: 503,
  });
  const fetchRequest: typeof fetch = () => {
    calls++;
    return Promise.resolve(
      calls === 3 ? last : Response.json({}, { status: 503 }),
    );
  };

  const response = await fetchGeminiWithRetry(
    url,
    options,
    fetchRequest,
    (delay) => {
      delays.push(delay);
      return Promise.resolve();
    },
  );

  assert(
    calls === 3 && response === last,
    "No se respetó el máximo de tres intentos",
  );
  assert(delays.length === 2, "Se esperó después del último intento");
  assert(delays[0] >= 2000 && delays[0] < 2500, "Primera espera incorrecta");
  assert(delays[1] >= 4000 && delays[1] < 4500, "Segunda espera incorrecta");
  const body = await response.json();
  assert(
    body.error.code === "service_unavailable",
    "Se perdió el detalle del último error",
  );
});

for (const status of [200, 400, 401, 403, 429, 500, 502]) {
  Deno.test(`HTTP ${status} devuelve la respuesta sin repetir solicitudes`, async () => {
    let calls = 0;
    const expected = Response.json({ status }, { status });
    const fetchRequest: typeof fetch = () => {
      calls++;
      return Promise.resolve(expected);
    };
    const response = await fetchGeminiWithRetry(
      url,
      options,
      fetchRequest,
      () => {
        throw new Error("Se esperó ante un resultado que no era 503");
      },
    );
    assert(
      calls === 1 && response === expected,
      "Se repitió una solicitud innecesaria",
    );
    assert(
      (await response.json()).status === status,
      "Se perdió el cuerpo de la respuesta",
    );
  });
}

Deno.test("un fallo de conexión se propaga al manejador del generador", async () => {
  const expected = new TypeError("test connection failure");
  let caught: unknown;
  let calls = 0;
  const fetchRequest: typeof fetch = () => {
    calls++;
    return Promise.reject(expected);
  };
  try {
    await fetchGeminiWithRetry(url, options, fetchRequest);
  } catch (error) {
    caught = error;
  }
  assert(
    calls === 1 && caught === expected,
    "Se perdió o se repitió el fallo de red",
  );
});
