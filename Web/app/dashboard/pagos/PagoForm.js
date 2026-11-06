"use client";
import { useState } from "react";
import { tokenActual } from "../../../lib/auth-client";

export default function PagoForm() {
  const [concepto, setConcepto] = useState("Reserva de prueba");
  const [monto, setMonto] = useState("150");
  const [cargando, setCargando] = useState(false);
  const [error, setError] = useState("");

  async function pagar(e) {
    e.preventDefault();
    setError("");
    setCargando(true);
    try {
      const token = await tokenActual();
      if (!token) throw new Error("Tu sesión expiró. Inicia sesión de nuevo.");
      const res = await fetch("/api/checkout", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
        body: JSON.stringify({ concepto, monto }),
      });
      const data = await res.json();
      if (!res.ok || !data.url) throw new Error(data.error || "No se pudo iniciar el pago");
      window.location.href = data.url; // Stripe Checkout (modo de prueba, solo tarjeta)
    } catch (err) {
      setError(err.message);
      setCargando(false);
    }
  }

  return (
    <form onSubmit={pagar} className="bg-white rounded-xl shadow p-6 space-y-3 max-w-lg">
      <label className="block text-sm text-slate-600">Concepto</label>
      <input className="w-full border rounded p-2" value={concepto}
        onChange={(e) => setConcepto(e.target.value)} maxLength={80} required />
      <label className="block text-sm text-slate-600">Monto (MXN)</label>
      <input className="w-full border rounded p-2" type="number" min="10" max="50000" step="0.01"
        value={monto} onChange={(e) => setMonto(e.target.value)} required />
      {error && <p className="text-red-600 text-sm">{error}</p>}
      <button disabled={cargando} className="bg-viex-blue text-white rounded px-4 py-2 disabled:opacity-60">
        {cargando ? "Redirigiendo a Stripe..." : "Pagar con tarjeta (modo de prueba)"}
      </button>
    </form>
  );
}
