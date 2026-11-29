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
    return NextResponse.json({ error: "No autorizado" }, { status: 401 });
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
  const metadata = construirMetadataAfiliacion({
    comercioId: comercio.id,
    userId: usuario.id,
    tarifa,
  });

  try {
    const stripe = getStripe();
    const paymentIntent = await stripe.paymentIntents.create({
      amount: tarifa.montoCentavos,
      currency: AFILIACION_MONEDA,
      description: `Afiliación mensual VIEX - ${nombreComercio}`,
      metadata,
    });

    return NextResponse.json({
      clientSecret: paymentIntent.client_secret,
      paymentIntentId: paymentIntent.id,
      comercioId: comercio.id,
      montoMxn: tarifa.montoMxn,
      moneda: AFILIACION_MONEDA,
    });
  } catch (err) {
    console.error("Error creando PaymentIntent de afiliación:", err?.message || err);
    return NextResponse.json(
      { error: "No se pudo preparar el cobro de afiliación" },
      { status: 500 }
    );
  }
}
