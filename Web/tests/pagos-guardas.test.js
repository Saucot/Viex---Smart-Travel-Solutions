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

  it("elimina del cliente cualquier mecanismo que acredite o actualice comercios directamente", () => {
    const cliente = leer("app/dashboard/pagos/PagosClient.js");
    expect(cliente).not.toContain("marcarPagadoRapido");
    expect(cliente).not.toContain("guardarCambios");
    expect(cliente).not.toMatch(/\.from\(["']comercios["']\)\s*\.update\(/);
    expect(cliente).not.toContain('estado_pago: "Pagado"');
    expect(cliente).not.toMatch(/:\s*(499|699)\b/);
    expect(cliente).toContain("Confirmación pendiente");
  });

  it("no envía importes editables desde PagoForm", () => {
    const form = leer("app/dashboard/pagos/PagoForm.js");
    expect(form).not.toContain('useState("150")');
    expect(form).not.toMatch(/JSON\.stringify\(\s*\{\s*concepto,\s*monto/);
  });

  it("elimina el fallback a la clave anónima de Supabase en el webhook", () => {
    const webhook = leer("app/api/stripe/webhook/route.js");
    expect(webhook).not.toContain("NEXT_PUBLIC_SUPABASE_ANON_KEY");
    expect(webhook).toContain("registrar_pago_afiliacion_mensual");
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
