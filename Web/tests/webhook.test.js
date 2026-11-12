import { describe, it, expect, vi, beforeEach } from "vitest";

const { desde, insertar } = vi.hoisted(() => ({ desde: vi.fn(), insertar: vi.fn() }));

vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));
vi.mock("@supabase/supabase-js", () => ({ createClient: () => ({ from: desde }) }));

import { POST } from "../app/api/stripe/webhook/route";
import { getStripe } from "../lib/stripe";

const constructEvent = vi.fn();
const pedir = (firma) =>
  new Request("http://localhost:3000/api/stripe/webhook", {
    method: "POST",
    headers: firma ? { "stripe-signature": firma } : {},
    body: "{}",
  });

const eventoPago = (extra = {}) => ({
  id: "evt_1",
  livemode: false,
  type: "checkout.session.completed",
  data: {
    object: {
      id: "cs_test_1",
      amount_total: 15000,
      payment_status: "paid",
      client_reference_id: "comercio-1",
      ...extra,
    },
  },
});

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv("STRIPE_WEBHOOK_SECRET", "whsec_test");
  vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "https://ejemplo.supabase.co");
  vi.stubEnv("NEXT_PUBLIC_SUPABASE_ANON_KEY", "llave-publica-de-prueba");
  getStripe.mockReturnValue({ webhooks: { constructEvent } });
  desde.mockReturnValue({ insert: insertar });
  insertar.mockResolvedValue({ error: null });
});

describe("POST /api/stripe/webhook", () => {
  it("rechaza si falta la firma", async () => {
    expect((await POST(pedir(null))).status).toBe(400);
  });

  it("rechaza una firma inválida", async () => {
    constructEvent.mockImplementation(() => { throw new Error("firma mala"); });
    expect((await POST(pedir("firma"))).status).toBe(400);
  });

  it("rechaza eventos de modo real y no guarda nada (defecto 4)", async () => {
    constructEvent.mockReturnValue(eventoPago({}) && { ...eventoPago(), livemode: true });
    expect((await POST(pedir("firma"))).status).toBe(400);
    expect(insertar).not.toHaveBeenCalled();
  });

  it("guarda el pago atado al comercio", async () => {
    constructEvent.mockReturnValue(eventoPago());
    expect((await POST(pedir("firma"))).status).toBe(200);
    expect(desde).toHaveBeenCalledWith("historial_pagos");
    expect(insertar).toHaveBeenCalledWith([
      expect.objectContaining({ stripe_session_id: "cs_test_1", comercio_id: "comercio-1", monto: 150, estado: "paid" }),
    ]);
  });

  it("no guarda nada si el pago no trae comercio", async () => {
    constructEvent.mockReturnValue(eventoPago({ client_reference_id: null }));
    expect((await POST(pedir("firma"))).status).toBe(200);
    expect(insertar).not.toHaveBeenCalled();
  });

  it("responde 500 si no se pudo guardar, para que Stripe reintente", async () => {
    constructEvent.mockReturnValue(eventoPago());
    insertar.mockResolvedValue({ error: { message: "fallo" } });
    expect((await POST(pedir("firma"))).status).toBe(500);
  });
});