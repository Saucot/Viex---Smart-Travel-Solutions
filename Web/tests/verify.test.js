import { describe, it, expect, vi, beforeEach } from "vitest";

vi.mock("../lib/auth-server", () => ({ usuarioDesdeRequest: vi.fn() }));
vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));

import { GET } from "../app/api/checkout/verify/route";
import { usuarioDesdeRequest } from "../lib/auth-server";
import { getStripe } from "../lib/stripe";

const retrieve = vi.fn();
const pedir = (id) =>
  new Request(`http://localhost:3000/api/checkout/verify?session_id=${id}`);

beforeEach(() => {
  vi.clearAllMocks();
  getStripe.mockReturnValue({ checkout: { sessions: { retrieve } } });
});

describe("GET /api/checkout/verify", () => {
  it("rechaza con 401 sin sesión", async () => {
    usuarioDesdeRequest.mockResolvedValue(null);
    expect((await GET(pedir("cs_test_1"))).status).toBe(401);
    expect(retrieve).not.toHaveBeenCalled();
  });

  it("rechaza identificadores que no son de Test Mode", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    expect((await GET(pedir("cs_live_1"))).status).toBe(400);
    expect(retrieve).not.toHaveBeenCalled();
  });

  it("no revela pagos de otro usuario (defecto 2)", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    retrieve.mockResolvedValue({ livemode: false, metadata: { user_id: "otro" }, payment_status: "paid" });
    expect((await GET(pedir("cs_test_1"))).status).toBe(404);
  });

  it("rechaza sesiones de modo real", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    retrieve.mockResolvedValue({ livemode: true, metadata: { user_id: "usuario-1" }, payment_status: "paid" });
    expect((await GET(pedir("cs_test_1"))).status).toBe(404);
  });

  it("confirma el pago propio solo si Stripe dice paid (defecto 3)", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    retrieve.mockResolvedValue({
      livemode: false, metadata: { user_id: "usuario-1" }, payment_status: "paid", amount_total: 15000, currency: "mxn",
    });
    const pagado = await (await GET(pedir("cs_test_1"))).json();
    expect(pagado.pagado).toBe(true);

    retrieve.mockResolvedValue({
      livemode: false, metadata: { user_id: "usuario-1" }, payment_status: "unpaid", amount_total: 15000, currency: "mxn",
    });
    const noPagado = await (await GET(pedir("cs_test_1"))).json();
    expect(noPagado.pagado).toBe(false);
  });
});
