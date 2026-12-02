import { describe, it, expect, vi, beforeEach } from "vitest";

vi.mock("../lib/auth-server", () => ({ usuarioDesdeRequest: vi.fn() }));
vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));

import { POST } from "../app/api/checkout/route";
import { usuarioDesdeRequest } from "../lib/auth-server";
import { getStripe } from "../lib/stripe";

const crear = vi.fn();
const pedir = (body) =>
  new Request("http://localhost:3000/api/checkout", { method: "POST", body: JSON.stringify(body) });

beforeEach(() => {
  vi.clearAllMocks();
  getStripe.mockReturnValue({ checkout: { sessions: { create: crear } } });
  crear.mockResolvedValue({ url: "https://checkout.stripe.test/sesion" });
});

describe("POST /api/checkout", () => {
  it("rechaza con 401 si no hay sesión y no llama a Stripe (defecto 1)", async () => {
    usuarioDesdeRequest.mockResolvedValue(null);
    const res = await POST(pedir({ concepto: "Reserva", monto: 100 }));
    expect(res.status).toBe(401);
    expect(crear).not.toHaveBeenCalled();
  });

  it("crea el pago ligado al usuario y sin payment_method_types", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    const res = await POST(pedir({ concepto: "Reserva", monto: 100 }));
    expect(res.status).toBe(200);
    expect(crear).toHaveBeenCalledWith(
      expect.objectContaining({
        mode: "payment",
        client_reference_id: "usuario-1",
        metadata: expect.objectContaining({ user_id: "usuario-1" }),
      })
    );
    // Stripe ya no acepta este campo: la tarjeta se configura en el Dashboard
    expect(crear.mock.calls[0][0]).not.toHaveProperty("payment_method_types");
  });

  it("regresa a la página con session_id para verificar el pago (defecto 3)", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    await POST(pedir({ concepto: "Reserva", monto: 100 }));
    const args = crear.mock.calls[0][0];
    expect(args.success_url).toContain("session_id={CHECKOUT_SESSION_ID}");
  });

  it("rechaza montos fuera de rango y conceptos vacíos", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    expect((await POST(pedir({ concepto: "Reserva", monto: 5 }))).status).toBe(400);
    expect((await POST(pedir({ concepto: "Reserva", monto: 99999 }))).status).toBe(400);
    expect((await POST(pedir({ concepto: "  ", monto: 100 }))).status).toBe(400);
    expect(crear).not.toHaveBeenCalled();
  });
});