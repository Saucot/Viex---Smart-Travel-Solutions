import { NextResponse } from "next/server";
import Stripe from "stripe";
import { createClient } from "@supabase/supabase-js";

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY);
// Usamos el cliente de Supabase para guardar el registro en la base de datos
const supabase = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY);

export async function POST(req) {
  const payload = await req.text();
  const sig = req.headers.get("stripe-signature");
  let event;

  try {
    // Validamos que la petición realmente venga de Stripe por seguridad
    event = stripe.webhooks.constructEvent(payload, sig, process.env.STRIPE_WEBHOOK_SECRET);
  } catch (err) {
    return NextResponse.json({ error: "Firma de Webhook inválida" }, { status: 400 });
  }

  // Si el pago fue completado con éxito
  if (event.type === "checkout.session.completed") {
    const session = event.data.object;
    
    // AISLAMIENTO: Identificamos qué comercio generó este cobro
    const comercioId = session.client_reference_id || (session.metadata && session.metadata.comercio_id);

    if (comercioId) {
      // Guardamos el pago atado estrictamente a este comercio
      const { error } = await supabase.from("historial_pagos").insert([
        {
          stripe_session_id: session.id,
          comercio_id: comercioId,
          monto: session.amount_total / 100,
          estado: session.payment_status,
          fecha_pago: new Date().toISOString()
        }
      ]);
      
      if (error) console.error("Error guardando en Supabase:", error);
    }
  }

  return NextResponse.json({ received: true });
}
