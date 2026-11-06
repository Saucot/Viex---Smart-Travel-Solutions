import { describe, it, expect, vi, beforeEach } from "vitest";

vi.mock("../lib/stripe", () => ({ getStripe: vi.fn() }));

import { POST } from "../app/api/stripe/webhook/route";
import { getStripe } from "../lib/stripe";

const constructEvent = vi.fn();
const pedir = (firma) =>
  new Request("http://localhost:3000/api/stripe/webhook", {
    method: "POST",
    headers: firma ? { "stripe-signature": firma } : {},
    body: "{}",
  });

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv("STRIPE_WEBHOOK_SECRET", "whsec_test");
  getStripe.mockReturnValue({ webhooks: { constructEvent } });
});

describe("POST /api/stripe/webhook", () => {
  it("rechaza si falta la firma", async () => {
    expect((await POST(pedir(null))).status).toBe(400);
  });

  it("rechaza una firma inválida", async () => {
    constructEvent.mockImplementation(() => { throw new Error("firma mala"); });
    expect((await POST(pedir("firma"))).status).toBe(400);
  });

  it("rechaza eventos de modo real (defecto 4)", async () => {
    constructEvent.mockReturnValue({ id: "evt_1", livemode: true, type: "checkout.session.completed", data: { object: {} } });
    expect((await POST(pedir("firma"))).status).toBe(400);
  });

  it("acepta eventos de Test Mode", async () => {
    constructEvent.mockReturnValue({
      id: "evt_1", livemode: false, type: "checkout.session.completed",
      data: { object: { id: "cs_test_1", amount_total: 15000, currency: "mxn" } },
    });
    expect((await POST(pedir("firma"))).status).toBe(200);
  });
});
