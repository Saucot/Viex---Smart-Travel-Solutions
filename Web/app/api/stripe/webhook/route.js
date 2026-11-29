import { NextResponse } from "next/server";
import { getStripe } from "../../../../lib/stripe";
import {
  AFILIACION_FLUJO,
  AFILIACION_MONEDA,
  AFILIACION_ORIGEN,
  AFILIACION_VERSION_CONTRATO,
  obtenerConfiguracionTarifaAfiliacion,
  obtenerConfiguracionTransicion,
} from "../../../../lib/afiliacion-config";
import { esUuidValido } from "../../../../lib/afiliacion-estado";
import {
  crearClienteSupabaseAdmin,
  obtenerComercioAutorizado,
  SupabaseAdminConfigError,
} from "../../../../lib/supabase-admin";

const EVENTOS_SOPORTADOS = new Set([
  "payment_intent.succeeded",
  "checkout.session.completed",
]);

function esReferenciaPaymentIntentValida(valor) {
  return typeof valor === "string" && /^pi_[A-Za-z0-9_]+$/.test(valor.trim());
}

function esEventoLegadoSinContrato(metadata) {
  if (!metadata || typeof metadata !== "object") return false;
  const sinVersionNueva = !metadata.version_contrato && !metadata.flujo;
  if (!sinVersionNueva) return false;
  return (
    Boolean(metadata.comercioId) ||
    metadata.origen === AFILIACION_ORIGEN
  );
}

function extraerReferenciaPaymentIntent(eventType, obj) {
  if (eventType === "payment_intent.succeeded") {
    return typeof obj?.id === "string" ? obj.id.trim() : null;
  }

  if (eventType === "checkout.session.completed") {
    const raw = obj?.payment_intent;
    if (typeof raw === "string") return raw.trim();
    if (raw && typeof raw === "object" && typeof raw.id === "string") {
      return raw.id.trim();
    }
  }

  return null;
}

function extraerMontoCentavosConfirmado(eventType, obj) {
  if (eventType === "checkout.session.completed") {
    return typeof obj?.amount_total === "number" ? obj.amount_total : null;
  }

  if (eventType === "payment_intent.succeeded") {
    const amount = typeof obj?.amount === "number" ? obj.amount : null;
    const amountReceived =
      typeof obj?.amount_received === "number" ? obj.amount_received : null;

    if (amount !== null && amountReceived !== null && amountReceived !== amount) {
      return null;
    }

    return amountReceived !== null ? amountReceived : amount;
  }

  return null;
}

function evaluarMarcaTemporalTransicion(event, obj, corteEpochSegundos) {
  const timestamps = [];
  if (typeof obj?.created === "number" && Number.isFinite(obj.created)) {
    timestamps.push(obj.created);
  }
  if (typeof event?.created === "number" && Number.isFinite(event.created)) {
    timestamps.push(event.created);
  }

  if (timestamps.length === 0) {
    return { valido: false, historico: false };
  }

  const esAnteriorAlCorte = timestamps.some((ts) => ts < corteEpochSegundos);
  return { valido: true, historico: esAnteriorAlCorte };
}

function validarMetadataAfiliacion(eventType, obj) {
  const metadata = obj?.metadata;
  if (!metadata || typeof metadata !== "object") {
    return { valido: false, error: "Metadata de afiliación ausente" };
  }

  if (
    metadata.origen !== AFILIACION_ORIGEN ||
    metadata.flujo !== AFILIACION_FLUJO ||
    String(metadata.version_contrato) !== AFILIACION_VERSION_CONTRATO
  ) {
    return { valido: false, error: "Metadata de afiliación inválida" };
  }

  const comercioId =
    typeof metadata.comercio_id === "string" ? metadata.comercio_id.trim() : "";
  if (!esUuidValido(comercioId)) {
    return { valido: false, error: "Identificador de comercio inválido en metadata" };
  }

  const userId =
    typeof metadata.user_id === "string" ? metadata.user_id.trim() : "";
  if (!userId) {
    return { valido: false, error: "Identificador de usuario ausente en metadata" };
  }

  if (
    eventType === "checkout.session.completed" &&
    obj.client_reference_id &&
    String(obj.client_reference_id).trim() !== comercioId
  ) {
    return {
      valido: false,
      error: "La referencia comercial de Checkout no coincide con la metadata",
    };
  }

  return {
    valido: true,
    comercioId,
    userId,
    tarifaCentavosMetadata:
      metadata.tarifa_centavos !== undefined ? Number(metadata.tarifa_centavos) : null,
  };
}

export async function POST(req) {
  const sig = req.headers.get("stripe-signature");
  if (!sig) {
    return NextResponse.json({ error: "Falta stripe-signature" }, { status: 400 });
  }

  const webhookSecret = process.env.STRIPE_WEBHOOK_SECRET;
  if (!webhookSecret) {
    return NextResponse.json(
      { error: "Falta STRIPE_WEBHOOK_SECRET en el servidor" },
      { status: 500 }
    );
  }

  let stripe;
  try {
    stripe = getStripe();
  } catch (err) {
    console.error("Configuración de Stripe rechazada en webhook:", err?.message || err);
    return NextResponse.json(
      { error: "Configuración de Stripe inválida en el servidor" },
      { status: 500 }
    );
  }

  const payload = await req.text();
  let event;

  try {
    event = stripe.webhooks.constructEvent(payload, sig, webhookSecret);
  } catch {
    return NextResponse.json({ error: "Firma de Webhook inválida" }, { status: 400 });
  }

  if (event.livemode) {
    return NextResponse.json({ error: "Modo real no permitido" }, { status: 400 });
  }

  if (!EVENTOS_SOPORTADOS.has(event.type)) {
    return NextResponse.json(
      { received: true, ignored: true, reason: "evento_no_soportado" },
      { status: 200 }
    );
  }

  const obj = event.data?.object;
  if (!obj || typeof obj !== "object") {
    return NextResponse.json({ error: "Objeto de evento inválido" }, { status: 400 });
  }

  if (obj.livemode === true) {
    return NextResponse.json({ error: "Modo real no permitido" }, { status: 400 });
  }

  // 1. Confirmar que el pago realmente se completo y corresponde a pago unico manual.
  if (event.type === "checkout.session.completed") {
    if (obj.mode !== undefined && obj.mode !== "payment") {
      return NextResponse.json(
        { error: "Solo se admiten pagos manuales únicos" },
        { status: 400 }
      );
    }

    if (obj.payment_status !== "paid") {
      return NextResponse.json(
        { received: true, ignored: true, reason: "pago_no_confirmado" },
        { status: 200 }
      );
    }
  } else if (event.type === "payment_intent.succeeded") {
    if (obj.status !== "succeeded") {
      return NextResponse.json(
        { received: true, ignored: true, reason: "pago_no_confirmado" },
        { status: 200 }
      );
    }
  }

  // 2. Proteccion de transicion para eventos historicos anteriores al nuevo flujo.
  if (esEventoLegadoSinContrato(obj.metadata)) {
    return NextResponse.json(
      {
        received: true,
        ignored: true,
        reason: "evento_historico_anterior_a_transicion",
      },
      { status: 200 }
    );
  }

  const transicion = obtenerConfiguracionTransicion();
  if (!transicion.activa) {
    return NextResponse.json(
      {
        error:
          "Transición de afiliaciones no activada en el servidor; evento no acreditado.",
      },
      { status: 503 }
    );
  }

  const marcaTemporal = evaluarMarcaTemporalTransicion(
    event,
    obj,
    transicion.corteEpochSegundos
  );
  if (!marcaTemporal.valido) {
    return NextResponse.json(
      { error: "Evento sin marca temporal verificable" },
      { status: 400 }
    );
  }

  if (marcaTemporal.historico) {
    return NextResponse.json(
      {
        received: true,
        ignored: true,
        reason: "evento_historico_anterior_a_transicion",
      },
      { status: 200 }
    );
  }

  // 3. Validar referencia canonica PaymentIntent (pi_...).
  const paymentIntentId = extraerReferenciaPaymentIntent(event.type, obj);
  if (!esReferenciaPaymentIntentValida(paymentIntentId)) {
    return NextResponse.json(
      { error: "Referencia PaymentIntent inválida o ausente" },
      { status: 400 }
    );
  }

  // 4. Validar metadata del contrato de afiliacion.
  const validacionMeta = validarMetadataAfiliacion(event.type, obj);
  if (!validacionMeta.valido) {
    return NextResponse.json({ error: validacionMeta.error }, { status: 400 });
  }

  // 5. Validar moneda MXN.
  if (String(obj.currency || "").toLowerCase() !== AFILIACION_MONEDA) {
    return NextResponse.json(
      { error: "Moneda inválida; solo se acepta MXN" },
      { status: 400 }
    );
  }

  // 6. Validar importe contra tarifa mensual centralizada en servidor.
  const tarifa = obtenerConfiguracionTarifaAfiliacion();
  if (!tarifa.configurada) {
    return NextResponse.json({ error: tarifa.error }, { status: 500 });
  }

  const montoCentavos = extraerMontoCentavosConfirmado(event.type, obj);
  if (!Number.isInteger(montoCentavos) || montoCentavos !== tarifa.montoCentavos) {
    return NextResponse.json(
      { error: "El importe recibido no coincide con la tarifa mensual autorizada" },
      { status: 400 }
    );
  }

  if (
    validacionMeta.tarifaCentavosMetadata !== null &&
    validacionMeta.tarifaCentavosMetadata !== tarifa.montoCentavos
  ) {
    return NextResponse.json(
      { error: "La metadata de tarifa no coincide con la configuración vigente" },
      { status: 400 }
    );
  }

  // 7. Obtener cliente admin de Supabase exclusivamente con service_role.
  let supabaseAdmin;
  try {
    supabaseAdmin = crearClienteSupabaseAdmin();
  } catch (err) {
    if (err instanceof SupabaseAdminConfigError) {
      return NextResponse.json({ error: err.message }, { status: 500 });
    }
    return NextResponse.json(
      { error: "Error de configuración de Supabase en el servidor" },
      { status: 500 }
    );
  }

  // 8. Verificar asociacion comercial antes de acreditar.
  const autorizacion = await obtenerComercioAutorizado({
    supabaseAdmin,
    comercioId: validacionMeta.comercioId,
    userId: validacionMeta.userId,
  });

  if (autorizacion.status === 500) {
    return NextResponse.json({ error: autorizacion.error }, { status: 500 });
  }

  if (!autorizacion.ok) {
    return NextResponse.json(
      { error: "Asociación comercial inválida para el pago recibido" },
      { status: 400 }
    );
  }

  // 9. Invocar la RPC atomica e idempotente mediante service_role.
  const { data, error: rpcError } = await supabaseAdmin.rpc(
    "registrar_pago_afiliacion_mensual",
    {
      p_comercio_id: validacionMeta.comercioId,
      p_referencia_externa: paymentIntentId,
      p_monto: tarifa.montoMxn,
    }
  );

  if (rpcError) {
    console.error("Error ejecutando registrar_pago_afiliacion_mensual:", rpcError.message || rpcError);
    return NextResponse.json(
      { error: "Error al registrar la afiliación en Supabase" },
      { status: 500 }
    );
  }

  const resultado = Array.isArray(data) ? data[0] : data;
  if (
    !resultado ||
    typeof resultado.aplicado !== "boolean" ||
    typeof resultado.duplicado !== "boolean" ||
    (!resultado.aplicado && !resultado.duplicado)
  ) {
    console.error("Respuesta inesperada de registrar_pago_afiliacion_mensual");
    return NextResponse.json(
      { error: "Respuesta inválida al acreditar la afiliación" },
      { status: 500 }
    );
  }

  return NextResponse.json(
    {
      received: true,
      aplicado: resultado.aplicado,
      duplicado: resultado.duplicado,
      referencia: paymentIntentId,
      periodo_inicio: resultado.periodo_inicio ?? null,
      periodo_fin: resultado.periodo_fin ?? null,
    },
    { status: 200 }
  );
}
