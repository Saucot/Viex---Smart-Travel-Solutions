import { NextResponse } from "next/server";
import { getStripe } from "../../../../lib/stripe";
import { usuarioDesdeRequest } from "../../../../lib/auth-server";
import {
  crearClienteSupabaseAdmin,
  obtenerComercioAutorizado,
  SupabaseAdminConfigError,
} from "../../../../lib/supabase-admin";

// Confirma con Stripe el estado de una Checkout Session de Test Mode.
// Solo responde si la sesion pertenece al usuario autenticado y, cuando aplica, al comercio autorizado.
// La acreditacion definitiva de la afiliacion ocurre exclusivamente mediante el webhook y la RPC en Supabase.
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

  let s;
  try {
    s = await getStripe().checkout.sessions.retrieve(id);
  } catch (err) {
    console.error("No se pudo verificar el pago:", err?.message || err);
    return NextResponse.json({ error: "Pago no encontrado" }, { status: 404 });
  }

  if (s.livemode || s.metadata?.user_id !== usuario.id) {
    return NextResponse.json({ error: "Pago no encontrado" }, { status: 404 });
  }

  const comercioId = s.metadata?.comercio_id || null;
  if (comercioId) {
    let supabaseAdmin;
    try {
      supabaseAdmin = crearClienteSupabaseAdmin();
    } catch (err) {
      if (err instanceof SupabaseAdminConfigError) {
        return NextResponse.json({ error: err.message }, { status: 500 });
      }
      return NextResponse.json({ error: "Error de configuración del servidor" }, { status: 500 });
    }

    const autorizacion = await obtenerComercioAutorizado({
      supabaseAdmin,
      comercioId,
      userId: usuario.id,
    });

    if (autorizacion.status === 500) {
      return NextResponse.json({ error: autorizacion.error }, { status: 500 });
    }

    if (!autorizacion.ok) {
      return NextResponse.json({ error: "Pago no encontrado" }, { status: 404 });
    }
  }

  const paymentIntentId =
    typeof s.payment_intent === "string"
      ? s.payment_intent
      : s.payment_intent?.id || null;
  const pagado = s.payment_status === "paid";

  return NextResponse.json({
    pagado,
    monto: s.amount_total,
    moneda: s.currency,
    paymentIntentId,
    comercioId,
    acreditacionPendienteWebhook: pagado,
  });
}
