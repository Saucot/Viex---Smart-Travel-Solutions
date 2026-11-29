"use client";
import { useEffect, useState } from "react";
import { tokenActual } from "../../../lib/auth-client";

const dinero = new Intl.NumberFormat("es-MX", { style: "currency", currency: "MXN" });

// Consulta con el servidor si Stripe registro el pago de una Checkout Session.
// Nunca marca la afiliacion como acreditada antes de que el webhook la persista en Supabase.
export default function EstadoPago({ sessionId, cancelado }) {
  const [estado, setEstado] = useState(sessionId ? "verificando" : null);
  const [monto, setMonto] = useState(null);

  useEffect(() => {
    if (!sessionId) return;
    let activo = true;
    (async () => {
      try {
        const token = await tokenActual();
        const res = await fetch(
          `/api/checkout/verify?session_id=${encodeURIComponent(sessionId)}`,
          {
            headers: { Authorization: `Bearer ${token}` },
          }
        );
        const data = await res.json();
        if (!activo) return;
        if (res.ok && data.pagado) {
          setMonto(data.monto);
          setEstado("pendiente_acreditacion");
        } else {
          setEstado("no_confirmado");
        }
      } catch {
        if (activo) setEstado("no_confirmado");
      }
    })();
    return () => {
      activo = false;
    };
  }, [sessionId]);

  if (cancelado) {
    return <p className="bg-amber-50 text-amber-700 rounded p-3 mb-4 max-w-lg">El pago de prueba fue cancelado.</p>;
  }
  if (estado === "verificando") {
    return <p className="bg-slate-100 text-slate-600 rounded p-3 mb-4 max-w-lg">Confirmando el pago con Stripe...</p>;
  }
  if (estado === "pendiente_acreditacion") {
    return (
      <p className="bg-blue-50 text-blue-700 rounded p-3 mb-4 max-w-lg">
        Pago de prueba recibido por Stripe{monto != null ? `: ${dinero.format(monto / 100)}` : ""}. Confirmación pendiente mientras el servidor acredita la afiliación.
      </p>
    );
  }
  if (estado === "no_confirmado") {
    return <p className="bg-red-50 text-red-700 rounded p-3 mb-4 max-w-lg">No se pudo confirmar el pago.</p>;
  }
  return null;
}
