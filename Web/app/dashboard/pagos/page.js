import PagoForm from './PagoForm';
import EstadoPago from './EstadoPago';
import { leerParametrosPago } from '../../../lib/pagos-params';

export const dynamic = 'force-dynamic';

export default async function Pagos(props) {
  const searchParams = await props.searchParams;
  const { sessionId, cancelado } = leerParametrosPago(searchParams);

  return (
    <>
      <h1 className="text-2xl font-bold mb-2">Pagos (modo de prueba)</h1>
      <p className="text-sm text-slate-500 mb-6">
        Simulación con Stripe Test Mode. Todos los pagos son con tarjeta y no se procesan transacciones reales.
      </p>

      <EstadoPago sessionId={sessionId} cancelado={cancelado} />

      <PagoForm />

      <p className="text-xs text-slate-400 mt-3">
        Tarjeta de prueba: 4242 4242 4242 4242, cualquier fecha futura y cualquier CVC.
      </p>

      <p className="text-sm text-slate-500 mt-8 max-w-lg">
        El historial de pagos se habilitará cuando los pagos se guarden por comercio en Supabase.
      </p>
    </>
  );
}
