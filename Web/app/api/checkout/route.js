import { NextResponse } from "next/server";
import { getStripe } from "../../../lib/stripe";
import { usuarioDesdeRequest } from "../../../lib/auth-server";

// Crea una sesion de Stripe Checkout en modo de prueba.
// Solo para usuarios con sesion valida y SOLO con tarjeta (todos los pagos de VIEX son con tarjeta virtual).
export async function POST(req) {
  const usuario = await usuarioDesdeRequest(req);
  if (!usuario) {
    return NextResponse.json({ error: "Inicia sesión para continuar" }, { status: 401 });
  }

  try {
    const { concepto, monto } = await req.json();

    const nombre = String(concepto || "").trim().slice(0, 80);
    const pesos = Number(monto);

    if (!nombre) {
      return NextResponse.json({ error: "Escribe un concepto" }, { status: 400 });
    }
    if (!Number.isFinite(pesos) || pesos < 10 || pesos > 50000) {
      return NextResponse.json({ error: "El monto debe estar entre $10 y $50,000 MXN" }, { status: 400 });
    }

    const origin = process.env.NEXT_PUBLIC_SITE_URL || new URL(req.url).origin;

    const session = await getStripe().checkout.sessions.create({
      mode: "payment",
      payment_method_types: ["card"], // solo tarjeta
      client_reference_id: usuario.id,
      line_items: [
        {
          quantity: 1,
          price_data: {
            currency: "mxn",
            unit_amount: Math.round(pesos * 100), // Stripe usa centavos
            product_data: { name: nombre },
          },
        },
      ],
      // Stripe reemplaza {CHECKOUT_SESSION_ID}; la pagina verifica el pago con el servidor.
      success_url: `${origin}/dashboard/pagos?session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${origin}/dashboard/pagos?estado=cancelado`,
      metadata: { origen: "viex-b2b", user_id: usuario.id },
    });

    return NextResponse.json({ url: session.url });
  } catch (err) {
    console.error("Error al crear el pago de prueba:", err);
    return NextResponse.json({ error: "No se pudo crear el pago de prueba" }, { status: 500 });
  }
}
