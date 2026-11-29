import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";

vi.mock("../lib/auth-server", () => ({ usuarioDesdeRequest: vi.fn() }));
vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));
vi.mock("../lib/supabase-admin", async (importOriginal) => {
  const actual = await importOriginal();
  return {
    ...actual,
    crearClienteSupabaseAdmin: vi.fn(),
  };
});

import { POST } from "../app/api/create-payment-intent/route";
import { usuarioDesdeRequest } from "../lib/auth-server";
import { getStripe } from "../lib/stripe";
import {
  crearClienteSupabaseAdmin,
  SupabaseAdminConfigError,
} from "../lib/supabase-admin";

const COMERCIO_ID = "11111111-1111-4111-8111-111111111111";
const USER_ID = "22222222-2222-4222-8222-222222222222";
const OTRO_USER_ID = "33333333-3333-4333-8333-333333333333";

const createPaymentIntent = vi.fn();
const maybeSingle = vi.fn();

function mockSupabaseComercio(resultado) {
  maybeSingle.mockResolvedValue(resultado);
  const eq = vi.fn(() => ({ maybeSingle }));
  const select = vi.fn(() => ({ eq }));
  const from = vi.fn(() => ({ select }));
  crearClienteSupabaseAdmin.mockReturnValue({ from });
  return { from, select, eq };
}

const pedir = (body) =>
  new Request("http://localhost:3000/api/create-payment-intent", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "550");
  vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "2026-11-01T00:00:00Z");
  vi.stubEnv("STRIPE_WEBHOOK_SECRET", "whsec_test");
  getStripe.mockReturnValue({ paymentIntents: { create: createPaymentIntent } });
  createPaymentIntent.mockResolvedValue({
    id: "pi_test_123",
    client_secret: "pi_test_123_secret_abc",
  });
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("POST /api/create-payment-intent", () => {
  it("rechaza con 401 a usuario no autenticado sin llamar a Stripe", async () => {
    usuarioDesdeRequest.mockResolvedValue(null);
    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(401);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 503 si falta la configuración de tarifa en el servidor", async () => {
    vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "");
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Café Central", usuario_id: USER_ID, auth_id: null },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(503);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 503 si falta VIEX_AFILIACION_TRANSICION_CORTE_UTC (flujo no habilitado)", async () => {
    vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "");
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Café Central", usuario_id: USER_ID, auth_id: null },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(503);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 503 si la fecha de corte de transición aún está en el futuro", async () => {
    vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "2099-01-01T00:00:00Z");
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Café Central", usuario_id: USER_ID, auth_id: null },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(503);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 503 si falta STRIPE_WEBHOOK_SECRET para acreditar pagos", async () => {
    vi.stubEnv("STRIPE_WEBHOOK_SECRET", "");
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Café Central", usuario_id: USER_ID, auth_id: null },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(503);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 400 si el navegador envía un importe manipulado", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Café Central", usuario_id: USER_ID, auth_id: null },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID, monto: 10 }));
    expect(res.status).toBe(400);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 403 si el comercio pertenece a otro usuario (usuario_id ajeno)", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Otro", usuario_id: OTRO_USER_ID, auth_id: null },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(403);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 403 si existe conflicto entre auth_id y usuario_id", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Conflicto", usuario_id: USER_ID, auth_id: OTRO_USER_ID },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(403);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 500 si falta la credencial service_role de Supabase", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    crearClienteSupabaseAdmin.mockImplementation(() => {
      throw new SupabaseAdminConfigError("Falta service_role");
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(500);
    expect(createPaymentIntent).not.toHaveBeenCalled();
  });

  it("rechaza con 500 si getStripe rechaza llave live", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Café Central", usuario_id: USER_ID, auth_id: null },
      error: null,
    });
    getStripe.mockImplementation(() => {
      throw new Error("Solo se permiten llaves de prueba de Stripe");
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(500);
  });

  it("crea PaymentIntent con tarifa del servidor y metadata generada en servidor", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    mockSupabaseComercio({
      data: {
        id: COMERCIO_ID,
        nombre: "Café Central",
        activo: true,
        usuario_id: null,
        auth_id: USER_ID,
      },
      error: null,
    });

    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body).toEqual({
      clientSecret: "pi_test_123_secret_abc",
      paymentIntentId: "pi_test_123",
      comercioId: COMERCIO_ID,
      montoMxn: 550,
      moneda: "mxn",
    });

    expect(createPaymentIntent).toHaveBeenCalledWith(
      expect.objectContaining({
        amount: 55000,
        currency: "mxn",
        metadata: {
          origen: "viex-b2b",
          flujo: "afiliacion_mensual",
          version_contrato: "2",
          comercio_id: COMERCIO_ID,
          user_id: USER_ID,
          tarifa_mxn: "550.00",
          tarifa_centavos: "55000",
        },
      })
    );
  });
});
