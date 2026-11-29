import { describe, it, expect, vi, beforeEach } from "vitest";

vi.mock("../lib/auth-server", () => ({ usuarioDesdeRequest: vi.fn() }));
vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));
vi.mock("../lib/supabase-admin", async (importOriginal) => {
  const actual = await importOriginal();
  return {
    ...actual,
    crearClienteSupabaseAdmin: vi.fn(),
  };
});

import { GET } from "../app/api/checkout/verify/route";
import { usuarioDesdeRequest } from "../lib/auth-server";
import { getStripe } from "../lib/stripe";
import { crearClienteSupabaseAdmin } from "../lib/supabase-admin";

const COMERCIO_ID = "11111111-1111-4111-8111-111111111111";

const retrieve = vi.fn();
const maybeSingle = vi.fn();

function mockSupabaseComercio(resultado) {
  maybeSingle.mockResolvedValue(resultado);
  const eq = vi.fn(() => ({ maybeSingle }));
  const select = vi.fn(() => ({ eq }));
  const from = vi.fn(() => ({ select }));
  crearClienteSupabaseAdmin.mockReturnValue({ from });
}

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

  it("no revela pagos de otro usuario", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    retrieve.mockResolvedValue({
      livemode: false,
      metadata: { user_id: "otro" },
      payment_status: "paid",
    });
    expect((await GET(pedir("cs_test_1"))).status).toBe(404);
  });

  it("no revela pagos asociados a un comercio ajeno", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Ajeno", usuario_id: "otro", auth_id: null },
      error: null,
    });
    retrieve.mockResolvedValue({
      livemode: false,
      metadata: { user_id: "usuario-1", comercio_id: COMERCIO_ID },
      payment_status: "paid",
      payment_intent: "pi_test_1",
      amount_total: 55000,
      currency: "mxn",
    });

    expect((await GET(pedir("cs_test_1"))).status).toBe(404);
  });

  it("rechaza sesiones de modo real", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    retrieve.mockResolvedValue({
      livemode: true,
      metadata: { user_id: "usuario-1" },
      payment_status: "paid",
    });
    expect((await GET(pedir("cs_test_1"))).status).toBe(404);
  });

  it("confirma el pago propio solo si Stripe dice paid y marca acreditación pendiente de webhook", async () => {
    usuarioDesdeRequest.mockResolvedValue({ id: "usuario-1" });
    mockSupabaseComercio({
      data: { id: COMERCIO_ID, nombre: "Propio", usuario_id: "usuario-1", auth_id: null },
      error: null,
    });
    retrieve.mockResolvedValue({
      livemode: false,
      metadata: { user_id: "usuario-1", comercio_id: COMERCIO_ID },
      payment_status: "paid",
      payment_intent: "pi_test_1",
      amount_total: 55000,
      currency: "mxn",
    });
    const pagado = await (await GET(pedir("cs_test_1"))).json();
    expect(pagado.pagado).toBe(true);
    expect(pagado.paymentIntentId).toBe("pi_test_1");
    expect(pagado.acreditacionPendienteWebhook).toBe(true);

    retrieve.mockResolvedValue({
      livemode: false,
      metadata: { user_id: "usuario-1", comercio_id: COMERCIO_ID },
      payment_status: "unpaid",
      payment_intent: "pi_test_1",
      amount_total: 55000,
      currency: "mxn",
    });
    const noPagado = await (await GET(pedir("cs_test_1"))).json();
    expect(noPagado.pagado).toBe(false);
    expect(noPagado.acreditacionPendienteWebhook).toBe(false);
  });
});
