import { NextResponse } from "next/server";
import { getStripe } from "../../../../lib/stripe";

// Stripe avisa aqui cuando un pago de prueba se completa.
// Requiere el cuerpo SIN procesar para verificar la firma, por eso se usa req.text().
export async function POST(req) {
  const secret = process.env.STRIPE_WEBHOOK_SECRET;
  const firma = req.headers.get("stripe-signature");

  if (!secret || !firma) {
    return NextResponse.json({ error: "Falta la firma o el secreto del webhook" }, { status: 400 });
  }

  const cuerpo = await req.text();
  let evento;
  try {
    evento = getStripe().webhooks.constructEvent(cuerpo, firma, secret);
  } catch (err) {
    console.error("Firma de webhook invalida:", err.message);
    return NextResponse.json({ error: "Firma invalida" }, { status: 400 });
  }

  // El MVP solo procesa eventos de Test Mode.
  if (evento.livemode) {
    console.error("Evento de modo real rechazado:", evento.id);
    return NextResponse.json({ error: "Solo se procesan eventos de Test Mode" }, { status: 400 });
  }

  if (evento.type === "checkout.session.completed") {
    const s = evento.data.object;
    console.log("Pago de prueba completado:", s.id, s.amount_total, s.currency);
    // Pendiente: guardar el pago en Supabase (tabla pagos con comercio/usuario y RLS).
  }

  return NextResponse.json({ received: true });
}
