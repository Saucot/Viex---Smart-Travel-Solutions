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

import { POST } from "../app/api/checkout/route";
import { usuarioDesdeRequest } from "../lib/auth-server";
import { getStripe } from "../lib/stripe";
import { crearClienteSupabaseAdmin } from "../lib/supabase-admin";

const COMERCIO_ID = "11111111-1111-4111-8111-111111111111";
const USER_ID = "22222222-2222-4222-8222-222222222222";
const OTRO_USER_ID = "33333333-3333-4333-8333-333333333333";

const crear = vi.fn();
const maybeSingle = vi.fn();

function mockSupabaseComercio(resultado) {
  maybeSingle.mockResolvedValue(resultado);
  const eq = vi.fn(() => ({ maybeSingle }));
  const select = vi.fn(() => ({ eq }));
  const from = vi.fn(() => ({ select }));
  crearClienteSupabaseAdmin.mockReturnValue({ from });
}

const pedir = (body) =>
  new Request("http://localhost:3000/api/checkout", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "550");
  vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "2026-11-01T00:00:00Z");
  vi.stubEnv("STRIPE_WEBHOOK_SECRET", "whsec_test");
  getStripe.mockReturnValue({ checkout: { sessions: { create: crear } } });
  crear.mockResolvedValue({ url: "https://checkout.stripe.test/sesion" });
  mockSupabaseComercio({
    data: { id: COMERCIO_ID, nombre: "Restaurante Laguna", usuario_id: USER_ID, auth_id: null },
    error: null,
  });
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("POST /api/checkout", () => {
  it("rechaza con 401 si no hay sesión y no llama a Stripe", async () => {
    usuarioDesdeRequest.mockResolvedValue(null);
    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(401);
    expect(crear).not.toHaveBeenCalled();
  });

  it("rechaza con 403 si el comercio es ajeno", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: OTRO_USER_ID });
    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(403);
    expect(crear).not.toHaveBeenCalled();
  });

  it("rechaza con 503 si la tarifa no está configurada en servidor", async () => {
    vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "");
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(503);
    expect(crear).not.toHaveBeenCalled();
  });

  it("rechaza con 503 si falta VIEX_AFILIACION_TRANSICION_CORTE_UTC o STRIPE_WEBHOOK_SECRET", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });

    vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "");
    expect((await POST(pedir({ comercioId: COMERCIO_ID }))).status).toBe(503);

    vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "2026-11-01T00:00:00Z");
    vi.stubEnv("STRIPE_WEBHOOK_SECRET", "");
    expect((await POST(pedir({ comercioId: COMERCIO_ID }))).status).toBe(503);

    expect(crear).not.toHaveBeenCalled();
  });

  it("rechaza con 400 si el cliente envía un importe manipulado", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    const res = await POST(pedir({ comercioId: COMERCIO_ID, monto: 25 }));
    expect(res.status).toBe(400);
    expect(crear).not.toHaveBeenCalled();
  });

  it("crea sesión ligada al comercio con tarifa del servidor, metadata en PaymentIntent y sin payment_method_types", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    const res = await POST(pedir({ comercioId: COMERCIO_ID }));
    expect(res.status).toBe(200);
    expect(crear).toHaveBeenCalledWith(
      expect.objectContaining({
        mode: "payment",
        client_reference_id: COMERCIO_ID,
        line_items: [
          expect.objectContaining({
            quantity: 1,
            price_data: expect.objectContaining({
              currency: "mxn",
              unit_amount: 55000,
            }),
          }),
        ],
        metadata: expect.objectContaining({
          origen: "viex-b2b",
          flujo: "afiliacion_mensual",
          version_contrato: "2",
          comercio_id: COMERCIO_ID,
          user_id: USER_ID,
          tarifa_centavos: "55000",
        }),
        payment_intent_data: expect.objectContaining({
          metadata: expect.objectContaining({
            comercio_id: COMERCIO_ID,
            user_id: USER_ID,
            flujo: "afiliacion_mensual",
            version_contrato: "2",
          }),
        }),
      })
    );
    expect(crear.mock.calls[0][0]).not.toHaveProperty("payment_method_types");
  });

  it("regresa a la página con session_id para verificar el pago", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: USER_ID });
    await POST(pedir({ comercioId: COMERCIO_ID }));
    const args = crear.mock.calls[0][0];
    expect(args.success_url).toContain("session_id={CHECKOUT_SESSION_ID}");
  });
});
