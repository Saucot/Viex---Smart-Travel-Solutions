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

  if (event.livemode) {
    return NextResponse.json({ error: "Modo real no permitido" }, { status: 400 });
  }

  if (event.type === "checkout.session.completed") {
    const session = event.data.object;
    const comercioId = session.metadata?.comercio_id || session.client_reference_id;
    const supabaseKey = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;

    if (comercioId && process.env.NEXT_PUBLIC_SUPABASE_URL && supabaseKey) {
      const supabase = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL, supabaseKey);
      const montoPagado = (session.amount_total || 0) / 100;
      const hoy = new Date().toISOString().split("T")[0];

      // 1. Guarda el registro en historial_pagos
      const { error: errorHistorial } = await supabase.from("historial_pagos").insert([
        {
          stripe_session_id: session.id,
          comercio_id: comercioId,
          monto: montoPagado,
          estado: session.payment_status || "completado",
        },
      ]);

      if (errorHistorial) console.error("Error guardando historial:", errorHistorial);

      // 2. Actualiza el estado y adeudo del comercio
      const { error: errorComercio } = await supabase
        .from("comercios")
        .update({
          estado_pago: "Pagado",
          monto_adeudo: 0,
          ultimo_pago: hoy,
        })
        .eq("id", comercioId);

      if (errorComercio) console.error("Error actualizando comercio:", errorComercio);
    }
  }

  return NextResponse.json({ received: true }, { status: 200 });
}