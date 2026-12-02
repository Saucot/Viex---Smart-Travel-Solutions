"use client";
import { useEffect, useState } from "react";
import { tokenActual } from "../../../lib/auth-client";

const dinero = new Intl.NumberFormat("es-MX", { style: "currency", currency: "MXN" });

// Muestra el resultado del pago SOLO despues de confirmarlo con el servidor y Stripe.
// Que aparezca session_id en la URL no basta para mostrar "pagado".
export default function EstadoPago({ sessionId, cancelado }) {
  const [estado, setEstado] = useState(sessionId ? "verificando" : null);
  const [monto, setMonto] = useState(null);

  useEffect(() => {
    if (!sessionId) return;
    let activo = true;
    (async () => {
      try {
        const token = await tokenActual();
        const res = await fetch(`/api/checkout/verify?session_id=${encodeURIComponent(sessionId)}`, {
          headers: { Authorization: `Bearer ${token}` },
        });
        const data = await res.json();
        if (!activo) return;
        if (res.ok && data.pagado) {
          setMonto(data.monto);
          setEstado("pagado");
        } else {
          setEstado("no_confirmado");
        }
      } catch {
        if (activo) setEstado("no_confirmado");
      }
    })();
    return () => { activo = false; };
  }, [sessionId]);

  if (cancelado) {
    return <p className="bg-amber-50 text-amber-700 rounded p-3 mb-4 max-w-lg">El pago de prueba fue cancelado.</p>;
  }
  if (estado === "verificando") {
    return <p className="bg-slate-100 text-slate-600 rounded p-3 mb-4 max-w-lg">Confirmando el pago con Stripe...</p>;
  }
  if (estado === "pagado") {
    return (
      <p className="bg-green-50 text-green-700 rounded p-3 mb-4 max-w-lg">
        Pago de prueba confirmado por Stripe{monto != null ? `: ${dinero.format(monto / 100)}` : ""}.
      </p>
    );
  }
  if (estado === "no_confirmado") {
    return <p className="bg-red-50 text-red-700 rounded p-3 mb-4 max-w-lg">No se pudo confirmar el pago.</p>;
  }
  return null;
}
