#!/usr/bin/env node

const required = [
  "VIEX_SUPABASE_URL",
  "VIEX_ACCESS_TOKEN",
  "VIEX_OWN_ITINERARIO_ID",
  "VIEX_OTHER_ITINERARIO_ID",
];

for (const name of required) {
  if (!process.env[name]) {
    console.error(`Falta la variable ${name}. No se imprime ningún token.`);
    process.exit(2);
  }
}

const endpoint = `${process.env.VIEX_SUPABASE_URL.replace(/\/$/, "")}/functions/v1/generar-itinerarios`;
const headers = {
  Authorization: `Bearer ${process.env.VIEX_ACCESS_TOKEN}`,
  "Content-Type": "application/json",
};

async function runCase(name, itinerarioId) {
  const response = await fetch(endpoint, {
    method: "POST",
    headers,
    body: JSON.stringify({ itinerario_id: itinerarioId }),
  });

  let body;
  try {
    body = await response.json();
  } catch {
    body = { non_json_response: true };
  }

  console.log(JSON.stringify({
    caso: name,
    status: response.status,
    ok: response.ok,
    error: typeof body?.error === "string" ? body.error : undefined,
    mensaje: typeof body?.mensaje === "string" ? body.mensaje : undefined,
  }));
}

await runCase("uuid_invalido", "not-a-uuid");
await runCase("itinerario_de_otro_usuario", process.env.VIEX_OTHER_ITINERARIO_ID);
await runCase("itinerario_propio", process.env.VIEX_OWN_ITINERARIO_ID);
