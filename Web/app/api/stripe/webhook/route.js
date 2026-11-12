import { NextResponse } from "next/server";
import { createClient } from "@supabase/supabase-js";
import { getStripe } from "../../../../lib/stripe";

// Cliente de Supabase para guardar el pago. Se crea al recibir la peticion, no al cargar el archivo.
// Lo correcto es una llave de servidor (SUPABASE_SERVICE_ROLE_KEY, SIN prefijo NEXT_PUBLIC_).
function clienteSupabase() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const llaveServidor = process.env.SUPABASE_SERVICE_ROLE_KEY;
  const key = llaveServidor || process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) return null;
  if (!llaveServidor) {
    console.warn("Webhook usando la llave publica de Supabase; conviene configurar SUPABASE_SERVICE_ROLE_KEY");
  }
  return createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
}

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
    return NextResponse.json({ error: "Firma de Webhook inválida" }, { status: 400 });
  }

  // El MVP solo procesa eventos de Test Mode.
  if (evento.livemode) {
    console.error("Evento de modo real rechazado:", evento.id);
    return NextResponse.json({ error: "Solo se procesan eventos de Test Mode" }, { status: 400 });
  }

  if (evento.type === "checkout.session.completed") {
    const session = evento.data.object;

    // AISLAMIENTO: identificamos que comercio genero este cobro
    const comercioId = session.client_reference_id || session.metadata?.comercio_id;

    if (comercioId) {
      const supabase = clienteSupabase();
      if (!supabase) {
        console.error("Faltan variables de Supabase para guardar el pago");
        return NextResponse.json({ error: "Configuración de base de datos incompleta" }, { status: 500 });
      }

      const { error } = await supabase.from("historial_pagos").insert([
        {
          stripe_session_id: session.id,
          comercio_id: comercioId,
          monto: session.amount_total / 100,
          estado: session.payment_status,
          fecha_pago: new Date().toISOString(),
        },
      ]);

      if (error) {
        console.error("Error guardando en Supabase:", error);
        // 500 para que Stripe reintente y el pago no se pierda en silencio
        return NextResponse.json({ error: "No se pudo guardar el pago" }, { status: 500 });
      }
    }
  }

  return NextResponse.json({ received: true });
}