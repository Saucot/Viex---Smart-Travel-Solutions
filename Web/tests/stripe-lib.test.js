import { describe, it, expect, vi, afterEach } from "vitest";
import { getStripe } from "../lib/stripe";

afterEach(() => vi.unstubAllEnvs());

describe("getStripe", () => {
  it("rechaza llaves de modo real (sk_live_ y rk_live_)", () => {
    vi.stubEnv("STRIPE_SECRET_KEY", "sk_live_123");
    expect(() => getStripe()).toThrow();

    vi.stubEnv("STRIPE_SECRET_KEY", "rk_live_123");
    expect(() => getStripe()).toThrow();
  });

  it("rechaza si falta la llave", () => {
    vi.stubEnv("STRIPE_SECRET_KEY", "");
    expect(() => getStripe()).toThrow();
  });

  it("acepta llaves de prueba", () => {
    vi.stubEnv("STRIPE_SECRET_KEY", "sk_test_123");
    expect(getStripe()).toBeTruthy();
  });
});
