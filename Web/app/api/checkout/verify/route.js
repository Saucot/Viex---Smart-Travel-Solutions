import { NextResponse } from "next/server";
import { getStripe } from "../../../../lib/stripe";
import { usuarioDesdeRequest } from "../../../../lib/auth-server";

// Confirma con Stripe si un pago de prueba se completo.
// Solo responde si la sesion de pago pertenece al usuario que pregunta.
export async function GET(req) {
  const usuario = await usuarioDesdeRequest(req);
  if (!usuario) {
    return NextResponse.json({ error: "Inicia sesión para continuar" }, { status: 401 });
  }

  const id = new URL(req.url).searchParams.get("session_id") || "";
  // Las sesiones de Test Mode siempre empiezan con cs_test_
  if (!id.startsWith("cs_test_")) {
    return NextResponse.json({ error: "Identificador de pago inválido" }, { status: 400 });
  }

  try {
    const s = await getStripe().checkout.sessions.retrieve(id);
    if (s.livemode || s.metadata?.user_id !== usuario.id) {
      return NextResponse.json({ error: "Pago no encontrado" }, { status: 404 });
    }
    return NextResponse.json({
      pagado: s.payment_status === "paid",
      monto: s.amount_total,
      moneda: s.currency,
    });
  } catch (err) {
    console.error("No se pudo verificar el pago:", err.message);
    return NextResponse.json({ error: "Pago no encontrado" }, { status: 404 });
  }
}
