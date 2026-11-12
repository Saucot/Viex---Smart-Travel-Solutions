import { NextResponse } from "next/server";
import { getStripe } from "../../../../lib/stripe";
import { createClient } from "@supabase/supabase-js";

export async function POST(req) {
  const sig = req.headers.get("stripe-signature");
  if (!sig) {
    return NextResponse.json({ error: "Falta stripe-signature" }, { status: 400 });
  }

  const payload = await req.text();
  let event;

  try {
    event = getStripe().webhooks.constructEvent(
      payload,
      sig,
      process.env.STRIPE_WEBHOOK_SECRET
    );
  } catch (err) {
    return NextResponse.json({ error: "Firma de Webhook inválida" }, { status: 400 });
  }

  // Bloquea eventos de producción (defecto 4)
  if (event.livemode) {
    return NextResponse.json({ error: "Modo real no permitido" }, { status: 400 });
  }

  if (event.type === "checkout.session.completed") {
    const session = event.data.object;
    const comercioId = session.client_reference_id || (session.metadata && session.metadata.comercio_id);

    if (comercioId && process.env.NEXT_PUBLIC_SUPABASE_URL && process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY) {
      const supabase = createClient(
        process.env.NEXT_PUBLIC_SUPABASE_URL,
        process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
      );

      const { error } = await supabase.from("historial_pagos").insert([
        {
          stripe_session_id: session.id,
          comercio_id: comercioId,
          monto: session.amount_total / 100,
          estado: session.payment_status,
          fecha_pago: new Date().toISOString(),
        },
      ]);

      if (error) console.error("Error guardando en Supabase:", error);
    }
  }

  return NextResponse.json({ received: true }, { status: 200 });
}
