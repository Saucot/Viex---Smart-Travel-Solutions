import PagoForm from "./PagoForm";
import { getStripe } from "../../../lib/stripe";

export const dynamic = "force-dynamic";

const dinero = new Intl.NumberFormat("es-MX", { style: "currency", currency: "MXN" });

async function ultimosPagos() {
  try {
    const lista = await getStripe().checkout.sessions.list({ limit: 10 });
    return lista.data.filter((s) => s.payment_status === "paid");
  } catch (err) {
    console.error("No se pudo leer el historial de Stripe:", err.message);
    return null;
  }
}

export default async function Pagos({ searchParams }) {
  const estado = searchParams?.estado;
  const pagos = await ultimosPagos();

  return (
    <>
      <h1 className="text-2xl font-bold mb-2">Pagos (modo de prueba)</h1>
      <p className="text-sm text-slate-500 mb-6">
        Simulación con Stripe Test Mode. No se procesan transacciones reales.
      </p>

      {estado === "exito" && (
        <p className="bg-green-50 text-green-700 rounded p-3 mb-4 max-w-lg">Pago de prueba completado correctamente.</p>
      )}
      {estado === "cancelado" && (
        <p className="bg-amber-50 text-amber-700 rounded p-3 mb-4 max-w-lg">El pago de prueba fue cancelado.</p>
      )}

      <PagoForm />

      <p className="text-xs text-slate-400 mt-3">
        Tarjeta de prueba: 4242 4242 4242 4242, cualquier fecha futura y cualquier CVC.
      </p>

      <h2 className="text-lg font-semibold mt-8 mb-3">Últimos pagos de prueba</h2>
      {pagos === null && <p className="text-sm text-slate-500">No se pudo consultar Stripe. Revisa STRIPE_SECRET_KEY.</p>}
      {pagos && pagos.length === 0 && <p className="text-sm text-slate-500">Todavía no hay pagos de prueba.</p>}
      {pagos && pagos.length > 0 && (
        <div className="space-y-2 max-w-lg">
          {pagos.map((s) => (
            <div key={s.id} className="bg-white rounded-lg shadow px-4 py-3 flex justify-between">
              <span className="text-sm text-slate-600">
                {new Date(s.created * 1000).toLocaleString("es-MX", { timeZone: "America/Mexico_City" })}
              </span>
              <span className="font-semibold">{dinero.format(s.amount_total / 100)}</span>
            </div>
          ))}
        </div>
      )}
    </>
  );
}
