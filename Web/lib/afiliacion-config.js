export const AFILIACION_MONEDA = "mxn";
export const AFILIACION_FLUJO = "afiliacion_mensual";
export const AFILIACION_VERSION_CONTRATO = "2";
export const AFILIACION_ORIGEN = "viex-b2b";
export const MONTO_MINIMO_MXN_CENTAVOS = 1000;

const MONTO_DECIMAL_REGEX = /^\d+(?:\.\d{1,2})?$/;
const ISO_CON_ZONA_REGEX =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})$/;

function parsearPesosACentavos(valorTexto) {
  const limpio = String(valorTexto).trim();
  if (!MONTO_DECIMAL_REGEX.test(limpio)) {
    return null;
  }
  const [parteEntera, parteDecimal = ""] = limpio.split(".");
  const pesos = Number.parseInt(parteEntera, 10);
  const centavos = Number.parseInt(parteDecimal.padEnd(2, "0"), 10);
  if (!Number.isSafeInteger(pesos) || !Number.isSafeInteger(centavos)) {
    return null;
  }
  return pesos * 100 + centavos;
}

/**
 * Lee la tarifa mensual exclusivamente desde configuracion de servidor.
 * No fija ninguna tarifa por defecto (ni $499 ni $699) sin autorizacion.
 */
export function obtenerConfiguracionTarifaAfiliacion() {
  const raw = process.env.VIEX_AFILIACION_MENSUAL_MXN;
  if (raw === undefined || raw === null || String(raw).trim() === "") {
    return {
      configurada: false,
      montoCentavos: null,
      montoMxn: null,
      montoMxnTexto: null,
      moneda: AFILIACION_MONEDA,
      error: "La tarifa mensual de afiliación no está configurada en el servidor.",
    };
  }

  const montoCentavos = parsearPesosACentavos(raw);
  if (montoCentavos === null || montoCentavos < MONTO_MINIMO_MXN_CENTAVOS) {
    return {
      configurada: false,
      montoCentavos: null,
      montoMxn: null,
      montoMxnTexto: null,
      moneda: AFILIACION_MONEDA,
      error: "La tarifa mensual configurada en el servidor es inválida.",
    };
  }

  const montoMxn = Number((montoCentavos / 100).toFixed(2));
  const montoMxnTexto = (montoCentavos / 100).toFixed(2);

  return {
    configurada: true,
    montoCentavos,
    montoMxn,
    montoMxnTexto,
    moneda: AFILIACION_MONEDA,
    error: null,
  };
}

/**
 * Subconjunto seguro para pasar desde un Server Component a la UI comercial.
 */
export function obtenerTarifaAfiliacionPublica(ahora = new Date()) {
  const activacion = obtenerEstadoActivacionPagos(ahora);
  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL || process.env.SUPABASE_URL;
  const tieneServiceRole = Boolean(supabaseUrl && process.env.SUPABASE_SERVICE_ROLE_KEY);
  const stripeKey = process.env.STRIPE_SECRET_KEY || "";
  const tieneStripePrueba =
    stripeKey.startsWith("sk_test_") || stripeKey.startsWith("rk_test_");

  return {
    configurada: activacion.tarifa.configurada,
    habilitado: Boolean(activacion.habilitado && tieneServiceRole && tieneStripePrueba),
    montoMxn: activacion.tarifa.configurada ? activacion.tarifa.montoMxn : null,
    moneda: activacion.tarifa.moneda,
  };
}

/**
 * El servidor nunca confia en el importe enviado por el navegador.
 * Si el cliente envia un campo `monto` y no coincide con la tarifa del servidor,
 * se rechaza explicitamente como importe manipulado.
 */
export function validarImporteClienteOpcional(montoCliente, tarifa) {
  if (montoCliente === undefined || montoCliente === null || montoCliente === "") {
    return { valido: true, error: null };
  }

  const numero = Number(montoCliente);
  if (!Number.isFinite(numero) || numero <= 0) {
    return {
      valido: false,
      error: "El importe enviado no coincide con la tarifa mensual autorizada.",
    };
  }

  const centavosCliente = Math.round(numero * 100);
  if (centavosCliente !== tarifa.montoCentavos) {
    return {
      valido: false,
      error: "El importe enviado no coincide con la tarifa mensual autorizada.",
    };
  }

  return { valido: true, error: null };
}

export function construirMetadataAfiliacion({ comercioId, userId, tarifa }) {
  return {
    origen: AFILIACION_ORIGEN,
    flujo: AFILIACION_FLUJO,
    version_contrato: AFILIACION_VERSION_CONTRATO,
    comercio_id: String(comercioId),
    user_id: String(userId),
    tarifa_mxn: tarifa.montoMxnTexto,
    tarifa_centavos: String(tarifa.montoCentavos),
  };
}

/**
 * Configuracion de corte para la transicion de pagos historicos.
 * No inventa ninguna fecha de corte ni activa la transicion automaticamente.
 */
export function obtenerConfiguracionTransicion() {
  const raw = process.env.VIEX_AFILIACION_TRANSICION_CORTE_UTC;
  if (raw === undefined || raw === null || String(raw).trim() === "") {
    return {
      activa: false,
      corteIso: null,
      corteEpochSegundos: null,
      motivo: "no_configurada",
    };
  }

  const limpio = String(raw).trim();
  if (!ISO_CON_ZONA_REGEX.test(limpio)) {
    return {
      activa: false,
      corteIso: null,
      corteEpochSegundos: null,
      motivo: "formato_invalido",
    };
  }

  const ms = Date.parse(limpio);
  if (!Number.isFinite(ms)) {
    return {
      activa: false,
      corteIso: null,
      corteEpochSegundos: null,
      motivo: "formato_invalido",
    };
  }

  return {
    activa: true,
    corteIso: new Date(ms).toISOString(),
    corteMs: ms,
    corteEpochSegundos: Math.floor(ms / 1000),
    motivo: "activa",
  };
}

/**
 * Verifica que toda la configuracion de servidor indispensable para cobrar
 * y acreditar afiliaciones mediante webhook este habilitada antes de iniciar
 * un PaymentIntent o Checkout Session.
 */
export function obtenerEstadoActivacionPagos(ahora = new Date()) {
  const tarifa = obtenerConfiguracionTarifaAfiliacion();
  const transicion = obtenerConfiguracionTransicion();

  if (!tarifa.configurada) {
    return {
      habilitado: false,
      status: 503,
      motivo: "tarifa_no_configurada",
      error: tarifa.error,
      tarifa,
      transicion,
    };
  }

  if (!transicion.activa) {
    return {
      habilitado: false,
      status: 503,
      motivo: "transicion_no_activada",
      error:
        "El flujo de afiliaciones mensuales aún no está habilitado en el servidor.",
      tarifa,
      transicion,
    };
  }

  const ahoraMs = ahora instanceof Date ? ahora.getTime() : Date.parse(ahora);
  if (Number.isFinite(ahoraMs) && ahoraMs < transicion.corteMs) {
    return {
      habilitado: false,
      status: 503,
      motivo: "transicion_pendiente_de_inicio",
      error:
        "El flujo de afiliaciones mensuales todavía no alcanza su fecha de inicio autorizada.",
      tarifa,
      transicion,
    };
  }

  const webhookSecret = process.env.STRIPE_WEBHOOK_SECRET;
  if (!webhookSecret || !String(webhookSecret).trim()) {
    return {
      habilitado: false,
      status: 503,
      motivo: "webhook_no_configurado",
      error:
        "El servidor no tiene configurada la firma de webhooks para acreditar pagos.",
      tarifa,
      transicion,
    };
  }

  return {
    habilitado: true,
    status: 200,
    motivo: "habilitado",
    error: null,
    tarifa,
    transicion,
  };
}
