"use client";
import { useState } from "react";
import { tokenActual } from "../../../lib/auth-client";

export default function PagoForm({ comercioId, tarifaMensual }) {
  const [cargando, setCargando] = useState(false);
  const [error, setError] = useState("");

  const pagosHabilitados = Boolean(
    tarifaMensual?.habilitado &&
      tarifaMensual?.configurada &&
      typeof tarifaMensual?.montoMxn === "number"
  );

  async function pagar(e) {
    e.preventDefault();
    if (!comercioId || !pagosHabilitados) return;

    setError("");
    setCargando(true);
    try {
      const token = await tokenActual();
      if (!token) throw new Error("Tu sesión expiró. Inicia sesión de nuevo.");
      const res = await fetch("/api/checkout", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ comercioId }),
      });
      const data = await res.json();
      if (!res.ok || !data.url) {
        throw new Error(data.error || "No se pudo iniciar el pago de afiliación");
      }
      window.location.href = data.url;
    } catch (err) {
      setError(err.message);
      setCargando(false);
    }
  }

  return (
    <form onSubmit={pagar} className="bg-white rounded-xl shadow p-6 space-y-3 max-w-lg">
      <label className="block text-sm text-slate-600">Concepto</label>
      <p className="w-full border rounded p-2 bg-slate-50 text-slate-700">
        Afiliación mensual VIEX (renovación manual)
      </p>
      <label className="block text-sm text-slate-600">Monto (MXN)</label>
      <p className="w-full border rounded p-2 bg-slate-50 text-slate-700">
        {pagosHabilitados
          ? `$${tarifaMensual.montoMxn.toLocaleString("es-MX", { minimumFractionDigits: 2 })} MXN`
          : "Pago de afiliación aún no habilitado en el servidor"}
      </p>
      {error && <p className="text-red-600 text-sm">{error}</p>}
      <button
        disabled={cargando || !comercioId || !pagosHabilitados}
        className="bg-viex-blue text-white rounded px-4 py-2 disabled:opacity-60"
      >
        {cargando ? "Redirigiendo a Stripe..." : "Pagar con tarjeta (modo de prueba)"}
      </button>
    </form>
  );
}
