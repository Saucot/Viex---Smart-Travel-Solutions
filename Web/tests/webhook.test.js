import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";

vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));
vi.mock("../lib/supabase-admin", async (importOriginal) => {
  const actual = await importOriginal();
  return {
    ...actual,
    crearClienteSupabaseAdmin: vi.fn(),
  };
});

import { POST } from "../app/api/stripe/webhook/route";
import { getStripe } from "../lib/stripe";
import {
  crearClienteSupabaseAdmin,
  SupabaseAdminConfigError,
} from "../lib/supabase-admin";

const COMERCIO_ID = "11111111-1111-4111-8111-111111111111";
const USER_ID = "22222222-2222-4222-8222-222222222222";
const OTRO_USER_ID = "33333333-3333-4333-8333-333333333333";

const CORTE_ISO = "2026-12-01T00:00:00Z";
const TS_POST_CORTE = Math.floor(Date.parse("2026-12-02T10:00:00Z") / 1000);
const TS_PRE_CORTE = Math.floor(Date.parse("2026-11-25T10:00:00Z") / 1000);

const constructEvent = vi.fn();
const rpc = vi.fn();
const maybeSingle = vi.fn();

function mockSupabase({ comercio = null, comercioError = null, rpcResult = null } = {}) {
  maybeSingle.mockResolvedValue({
    data:
      comercio === null
        ? { id: COMERCIO_ID, nombre: "Café Central", activo: true, usuario_id: USER_ID, auth_id: null }
        : comercio,
    error: comercioError,
  });

  if (rpcResult) {
    rpc.mockResolvedValue(rpcResult);
  } else {
    rpc.mockResolvedValue({
      data: [
        {
          aplicado: true,
          duplicado: false,
          periodo_inicio: "2026-12-02T10:00:00Z",
          periodo_fin: "2027-01-02T10:00:00Z",
        },
      ],
      error: null,
    });
  }

  const eq = vi.fn(() => ({ maybeSingle }));
  const select = vi.fn(() => ({ eq }));
  const from = vi.fn(() => ({ select }));
  crearClienteSupabaseAdmin.mockReturnValue({ from, rpc });
}

function metadataValida(extra = {}) {
  return {
    origen: "viex-b2b",
    flujo: "afiliacion_mensual",
    version_contrato: "2",
    comercio_id: COMERCIO_ID,
    user_id: USER_ID,
    tarifa_mxn: "550.00",
    tarifa_centavos: "55000",
    ...extra,
  };
}

function eventoPaymentIntent(overrides = {}) {
  return {
    id: "evt_pi_1",
    livemode: false,
    created: TS_POST_CORTE,
    type: "payment_intent.succeeded",
    data: {
      object: {
        id: "pi_test_primera",
        livemode: false,
        created: TS_POST_CORTE,
        status: "succeeded",
        amount: 55000,
        amount_received: 55000,
        currency: "mxn",
        metadata: metadataValida(),
        ...(overrides.object || {}),
      },
    },
    ...overrides.event,
  };
}

function eventoCheckout(overrides = {}) {
  return {
    id: "evt_cs_1",
    livemode: false,
    created: TS_POST_CORTE,
    type: "checkout.session.completed",
    data: {
      object: {
        id: "cs_test_1",
        livemode: false,
        created: TS_POST_CORTE,
        mode: "payment",
        payment_status: "paid",
        payment_intent: "pi_test_checkout_1",
        client_reference_id: COMERCIO_ID,
        amount_total: 55000,
        currency: "mxn",
        metadata: metadataValida(),
        ...(overrides.object || {}),
      },
    },
    ...overrides.event,
  };
}

const pedir = (firma = "t=1,v1=sig", rawBody = '{"raw":"payload"}') =>
  new Request("http://localhost:3000/api/stripe/webhook", {
    method: "POST",
    headers: firma ? { "stripe-signature": firma } : {},
    body: rawBody,
  });

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv("STRIPE_WEBHOOK_SECRET", "whsec_test");
  vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "550");
  vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", CORTE_ISO);
  getStripe.mockReturnValue({ webhooks: { constructEvent } });
  mockSupabase();
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("POST /api/stripe/webhook", () => {
  it("rechaza si falta la firma stripe-signature", async () => {
    const res = await POST(pedir(null));
    expect(res.status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("valida la firma usando el cuerpo original sin alteraciones y rechaza firma inválida", async () => {
    const cuerpoOriginal = '{"id":"evt_1","raw":true}';
    constructEvent.mockImplementation(() => {
      throw new Error("firma mala");
    });

    const res = await POST(pedir("firma_invalida", cuerpoOriginal));
    expect(res.status).toBe(400);
    expect(constructEvent).toHaveBeenCalledWith(cuerpoOriginal, "firma_invalida", "whsec_test");
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza si getStripe detecta llave live (500)", async () => {
    getStripe.mockImplementation(() => {
      throw new Error("Solo se permiten llaves de prueba de Stripe");
    });

    const res = await POST(pedir());
    expect(res.status).toBe(500);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza eventos live (400)", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({ event: { livemode: true } })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("no acredita un Checkout pendiente de pago (payment_status != paid)", async () => {
    constructEvent.mockReturnValue(
      eventoCheckout({ object: { payment_status: "unpaid" } })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body).toEqual({
      received: true,
      ignored: true,
      reason: "pago_no_confirmado",
    });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("no acredita un PaymentIntent no confirmado (status != succeeded)", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({ object: { status: "processing" } })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body.ignored).toBe(true);
    expect(body.reason).toBe("pago_no_confirmado");
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza moneda incorrecta (distinta de MXN)", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({ object: { currency: "usd" } })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza importe manipulado o distinto de la tarifa del servidor", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({ object: { amount: 1000, amount_received: 1000 } })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza tarifa sin configurar en servidor (500)", async () => {
    vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "");
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(500);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza metadata inválida o comercio no UUID", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({
        object: { metadata: metadataValida({ comercio_id: "no-es-uuid" }) },
      })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rechaza cuando el usuario en metadata no es propietario del comercio", async () => {
    mockSupabase({
      comercio: { id: COMERCIO_ID, nombre: "Ajeno", usuario_id: OTRO_USER_ID, auth_id: null },
    });
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("devuelve 500 si falta la credencial service_role (sin fallback a anon key)", async () => {
    crearClienteSupabaseAdmin.mockImplementation(() => {
      throw new SupabaseAdminConfigError("Falta SUPABASE_SERVICE_ROLE_KEY");
    });
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(500);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("devuelve 500 cuando falla la RPC en Supabase (no responde éxito falso)", async () => {
    mockSupabase({
      rpcResult: { data: null, error: { message: "connection error" } },
    });
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(500);
  });

  it("acredita primera afiliación invocando registrar_pago_afiliacion_mensual con pi_ y pesos MXN", async () => {
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("registrar_pago_afiliacion_mensual", {
      p_comercio_id: COMERCIO_ID,
      p_referencia_externa: "pi_test_primera",
      p_monto: 550,
    });

    const body = await res.json();
    expect(body).toEqual({
      received: true,
      aplicado: true,
      duplicado: false,
      referencia: "pi_test_primera",
      periodo_inicio: "2026-12-02T10:00:00Z",
      periodo_fin: "2027-01-02T10:00:00Z",
    });
  });

  it("maneja renovación anticipada conservando el periodo calculado por la RPC", async () => {
    mockSupabase({
      comercio: {
        id: COMERCIO_ID,
        nombre: "Café Central",
        activo: true,
        usuario_id: USER_ID,
        auth_id: null,
        afiliacion_vigente_hasta: "2027-01-02T10:00:00Z",
      },
      rpcResult: {
        data: [
          {
            aplicado: true,
            duplicado: false,
            periodo_inicio: "2027-01-02T10:00:00Z",
            periodo_fin: "2027-02-02T10:00:00Z",
          },
        ],
        error: null,
      },
    });
    constructEvent.mockReturnValue(
      eventoPaymentIntent({ object: { id: "pi_test_renovacion" } })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body.aplicado).toBe(true);
    expect(body.duplicado).toBe(false);
    expect(body.periodo_inicio).toBe("2027-01-02T10:00:00Z");
    expect(body.periodo_fin).toBe("2027-02-02T10:00:00Z");
  });

  it("maneja evento duplicado reportando aplicado=false y duplicado=true", async () => {
    mockSupabase({
      rpcResult: {
        data: [
          {
            aplicado: false,
            duplicado: true,
            periodo_inicio: "2026-12-02T10:00:00Z",
            periodo_fin: "2027-01-02T10:00:00Z",
          },
        ],
        error: null,
      },
    });
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body.aplicado).toBe(false);
    expect(body.duplicado).toBe(true);
    expect(body.referencia).toBe("pi_test_primera");
  });

  it("usa el mismo PaymentIntent canónico para checkout.session.completed y payment_intent.succeeded de la misma transacción", async () => {
    const piCompartido = "pi_test_misma_tx";

    rpc
      .mockResolvedValueOnce({
        data: [
          {
            aplicado: true,
            duplicado: false,
            periodo_inicio: "2026-12-02T10:00:00Z",
            periodo_fin: "2027-01-02T10:00:00Z",
          },
        ],
        error: null,
      })
      .mockResolvedValueOnce({
        data: [
          {
            aplicado: false,
            duplicado: true,
            periodo_inicio: "2026-12-02T10:00:00Z",
            periodo_fin: "2027-01-02T10:00:00Z",
          },
        ],
        error: null,
      });

    // 1. Llega checkout.session.completed (debe usar payment_intent, nunca cs_test_...)
    constructEvent.mockReturnValueOnce(
      eventoCheckout({ object: { id: "cs_test_misma_tx", payment_intent: piCompartido } })
    );
    const res1 = await POST(pedir());
    expect(res1.status).toBe(200);
    const body1 = await res1.json();
    expect(body1.aplicado).toBe(true);
    expect(body1.duplicado).toBe(false);
    expect(body1.referencia).toBe(piCompartido);

    // 2. Llega payment_intent.succeeded de la misma transaccion
    constructEvent.mockReturnValueOnce(
      eventoPaymentIntent({ object: { id: piCompartido } })
    );
    const res2 = await POST(pedir());
    expect(res2.status).toBe(200);
    const body2 = await res2.json();
    expect(body2.aplicado).toBe(false);
    expect(body2.duplicado).toBe(true);
    expect(body2.referencia).toBe(piCompartido);

    // Ambas llamadas a la RPC usaron exactamente la referencia pi_...
    expect(rpc).toHaveBeenNthCalledWith(1, "registrar_pago_afiliacion_mensual", {
      p_comercio_id: COMERCIO_ID,
      p_referencia_externa: piCompartido,
      p_monto: 550,
    });
    expect(rpc).toHaveBeenNthCalledWith(2, "registrar_pago_afiliacion_mensual", {
      p_comercio_id: COMERCIO_ID,
      p_referencia_externa: piCompartido,
      p_monto: 550,
    });
  });

  it("ignora sin acreditar un evento histórico anterior a la fecha de corte de transición", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({
        event: { created: TS_PRE_CORTE },
        object: { created: TS_PRE_CORTE },
      })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body).toEqual({
      received: true,
      ignored: true,
      reason: "evento_historico_anterior_a_transicion",
    });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("ignora sin acreditar un evento histórico legado sin metadata del nuevo contrato", async () => {
    constructEvent.mockReturnValue(
      eventoPaymentIntent({
        object: {
          metadata: {
            comercioId: COMERCIO_ID,
            userId: USER_ID,
          },
        },
      })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body.ignored).toBe(true);
    expect(body.reason).toBe("evento_historico_anterior_a_transicion");
    expect(rpc).not.toHaveBeenCalled();
  });

  it("no descarta un pago nuevo válido creado exactamente en la marca de corte de transición", async () => {
    const tsCorteExacto = Math.floor(Date.parse(CORTE_ISO) / 1000);
    constructEvent.mockReturnValue(
      eventoPaymentIntent({
        event: { created: tsCorteExacto },
        object: { created: tsCorteExacto, id: "pi_test_en_corte" },
      })
    );

    const res = await POST(pedir());
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body.aplicado).toBe(true);
    expect(body.referencia).toBe("pi_test_en_corte");
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it("falla cerrado con 503 si la transición no está activada (sin corte configurado)", async () => {
    vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "");
    constructEvent.mockReturnValue(eventoPaymentIntent());

    const res = await POST(pedir());
    expect(res.status).toBe(503);
    expect(rpc).not.toHaveBeenCalled();
  });
});
