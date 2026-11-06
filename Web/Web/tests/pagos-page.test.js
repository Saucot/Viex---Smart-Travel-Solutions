import { describe, it, expect } from "vitest";
import fs from "node:fs";
import path from "node:path";
import { leerParametrosPago } from "../lib/pagos-params";

const leer = (ruta) => fs.readFileSync(path.join(process.cwd(), ruta), "utf8");

describe("parámetros de la página de pagos", () => {
  it("lee los parámetros como promesa (defecto 3)", async () => {
    const r = await leerParametrosPago(Promise.resolve({ session_id: "cs_test_1" }));
    expect(r.sessionId).toBe("cs_test_1");
    expect(r.cancelado).toBe(false);
  });

  it("marca el pago como cancelado desde la URL", async () => {
    const r = await leerParametrosPago(Promise.resolve({ estado: "cancelado" }));
    expect(r.cancelado).toBe(true);
    expect(r.sessionId).toBeUndefined();
  });

  it("ignora valores que no son texto", async () => {
    const r = await leerParametrosPago(Promise.resolve({ session_id: ["a", "b"] }));
    expect(r.sessionId).toBeUndefined();
  });
});

describe("página de pagos", () => {
  it("usa el lector y no accede a los parámetros de forma directa (defecto 3)", () => {
    const fuente = leer("app/dashboard/pagos/page.js");
    expect(fuente).toContain("leerParametrosPago(searchParams)");
    expect(fuente).not.toMatch(/searchParams\??\./);
  });

  it("no expone el historial global de Stripe (defecto 2)", () => {
    const fuente = leer("app/dashboard/pagos/page.js");
    expect(fuente).not.toContain("sessions.list");
  });
});

describe("guía de Vercel", () => {
  it("usa la carpeta Web y no menciona Next.js 14 (defecto 5)", () => {
    const guia = leer("GUIA_STRIPE_VERCEL.md");
    expect(guia).toContain("Root Directory");
    expect(guia).toContain("`Web`");
    expect(guia).not.toContain("next@14");
  });
});
