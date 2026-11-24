import { NextResponse } from "next/server";
import Stripe from "stripe";
import { createClient } from "@supabase/supabase-js";

export async function POST(req) {
  try {
    const authHeader = req.headers.get("authorization");
    if (!authHeader?.startsWith("Bearer ")) {
      return NextResponse.json({ error: "No autorizado" }, { status: 401 });
    }

    const token = authHeader.split(" ")[1];
    const supabase = createClient(
      process.env.NEXT_PUBLIC_SUPABASE_URL,
      process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
    );

    const { data: { user }, error: authError } = await supabase.auth.getUser(token);
    if (authError || !user) {
      return NextResponse.json({ error: "Sesión inválida" }, { status: 401 });
    }

    const { comercioId, concepto, monto } = await req.json();
    const montoFinal = Number(monto);

    if (!comercioId || !montoFinal || montoFinal < 10) {
      return NextResponse.json({ error: "Monto inválido (mínimo $10 MXN)" }, { status: 400 });
    }

    const stripe = new Stripe(process.env.STRIPE_SECRET_KEY);
    const paymentIntent = await stripe.paymentIntents.create({
      amount: Math.round(montoFinal * 100),
      currency: "mxn",
      description: concepto || "Suscripción VIEX",
      metadata: {
        comercioId: String(comercioId),
        userId: user.id,
      },
    });

    return NextResponse.json({ clientSecret: paymentIntent.client_secret });
  } catch (err) {
    console.error("Error creando PaymentIntent:", err);
    return NextResponse.json(
      { error: err.message || "Error interno al crear el cobro" },
      { status: 500 }
    );
  }
}