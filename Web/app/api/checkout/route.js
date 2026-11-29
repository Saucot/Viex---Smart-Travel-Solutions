import { NextResponse } from "next/server";
import { getStripe } from "../../../lib/stripe";
import { usuarioDesdeRequest } from "../../../lib/auth-server";
import {
  AFILIACION_MONEDA,
  construirMetadataAfiliacion,
  obtenerEstadoActivacionPagos,
  validarImporteClienteOpcional,
} from "../../../lib/afiliacion-config";
import {
  crearClienteSupabaseAdmin,
  obtenerComercioAutorizado,
  SupabaseAdminConfigError,
} from "../../../lib/supabase-admin";

export async function POST(req) {
  const usuario = await usuarioDesdeRequest(req);
  if (!usuario) {
    return NextResponse.json({ error: "Inicia sesión para continuar" }, { status: 401 });
  }

  let body;
  try {
    body = await req.json();
  } catch {
    return NextResponse.json({ error: "Solicitud JSON inválida" }, { status: 400 });
  }

  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Solicitud inválida" }, { status: 400 });
  }

  const comercioId =
    typeof body.comercioId === "string"
      ? body.comercioId.trim()
      : typeof body.comercio_id === "string"
      ? body.comercio_id.trim()
      : "";

  if (!comercioId) {
    return NextResponse.json({ error: "Debes indicar el comercio a renovar" }, { status: 400 });
  }

  const activacion = obtenerEstadoActivacionPagos();
  if (!activacion.habilitado) {
    return NextResponse.json({ error: activacion.error }, { status: activacion.status });
  }
  const { tarifa } = activacion;

  const validacionImporte = validarImporteClienteOpcional(body.monto, tarifa);
  if (!validacionImporte.valido) {
    return NextResponse.json({ error: validacionImporte.error }, { status: 400 });
  }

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

  if (!autorizacion.ok) {
    return NextResponse.json({ error: autorizacion.error }, { status: autorizacion.status });
  }

  const { comercio } = autorizacion;
  const nombreComercio = String(comercio.nombre || "Comercio").trim().slice(0, 80);
  const descripcion = `Afiliación mensual VIEX - ${nombreComercio}`;
  const metadata = construirMetadataAfiliacion({
    comercioId: comercio.id,
    userId: usuario.id,
    tarifa,
  });

  try {
    const origin = process.env.NEXT_PUBLIC_SITE_URL || new URL(req.url).origin;

    const session = await getStripe().checkout.sessions.create({
      mode: "payment",
      client_reference_id: comercio.id,
      line_items: [
        {
          quantity: 1,
          price_data: {
            currency: AFILIACION_MONEDA,
            unit_amount: tarifa.montoCentavos,
            product_data: { name: descripcion },
          },
        },
      ],
      success_url: `${origin}/dashboard/pagos?session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${origin}/dashboard/pagos?estado=cancelado`,
      metadata,
      payment_intent_data: {
        description: descripcion,
        metadata,
      },
    });

    return NextResponse.json({
      url: session.url,
      comercioId: comercio.id,
      montoMxn: tarifa.montoMxn,
      moneda: AFILIACION_MONEDA,
    });
  } catch (err) {
    console.error("Error al crear el pago de afiliación:", err?.message || err);
    return NextResponse.json(
      { error: "No se pudo crear la sesión de pago" },
      { status: 500 }
    );
  }
}
