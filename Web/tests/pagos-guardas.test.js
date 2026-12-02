import { describe, it, expect } from "vitest";
import fs from "node:fs";
import path from "node:path";

const leer = (ruta) => fs.readFileSync(path.join(process.cwd(), ruta), "utf8");

describe("página de pagos", () => {
  it("espera los parámetros de la URL como promesa (defecto 3)", () => {
    const fuente = leer("app/dashboard/pagos/page.js");
    expect(fuente).toMatch(/await\s+(props\.)?searchParams/);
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
