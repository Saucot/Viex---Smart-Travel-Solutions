import { NextResponse } from "next/server";
import { createClient } from "@supabase/supabase-js";

const supabaseAdmin = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

export async function POST(request) {
  try {
    const authHeader = request.headers.get("authorization");
    if (!authHeader) {
      return NextResponse.json({ error: "No autorizado." }, { status: 401 });
    }

    const token = authHeader.replace("Bearer ", "");
    const { data: { user }, error: authError } = await supabaseAdmin.auth.getUser(token);

    if (authError || !user) {
      return NextResponse.json({ error: "Sesión inválida." }, { status: 401 });
    }

    const body = await request.json();
    const {
      comercioId,
      codigoPostal,
      asentamientoId,
      colonia,
      municipio,
      estado,
      calle,
      numeroExterior,
      numeroInterior,
      referencias,
      latitud,
      longitud,
    } = body;

    if (!comercioId || !/^\d{5}$/.test(codigoPostal) || !colonia || !calle || !numeroExterior) {
      return NextResponse.json({ error: "Faltan campos obligatorios del domicilio." }, { status: 400 });
    }

    if (typeof latitud !== "number" || typeof longitud !== "number") {
      return NextResponse.json({ error: "Debes confirmar la ubicación en el mapa." }, { status: 400 });
    }

    // Buscar si ya existe un domicilio para este comercio para actualizarlo o crear uno nuevo
    const { data: existente } = await supabaseAdmin
      .from("domicilios")
      .select("id")
      .eq("comercio_id", comercioId)
      .maybeSingle();

    const payload = {
      comercio_id: comercioId,
      codigo_postal: codigoPostal,
      asentamiento_id: asentamientoId || null,
      colonia: colonia.trim(),
      municipio: municipio.trim(),
      estado: estado.trim(),
      calle: calle.trim(),
      numero_exterior: numeroExterior.trim(),
      numero_interior: numeroInterior?.trim() || null,
      referencias: referencias?.trim() || null,
      latitud,
      longitud,
      origen_punto: "pin_usuario",
      ubicacion_confirmada: true,
      confirmado_en: new Date().toISOString(),
    };

    let resultado;
    if (existente) {
      const { data, error } = await supabaseAdmin
        .from("domicilios")
        .update(payload)
        .eq("id", existente.id)
        .select()
        .single();
      if (error) throw error;
      resultado = data;
    } else {
      const { data, error } = await supabaseAdmin
        .from("domicilios")
        .insert(payload)
        .select()
        .single();
      if (error) throw error;
      resultado = data;
    }

    // Sincronizar también el texto legible en la tabla comercios
    const direccionFormateada = `${calle.trim()} #${numeroExterior.trim()}${
      numeroInterior ? ` Int. ${numeroInterior.trim()}` : ""
    }, Col. ${colonia.trim()}, C.P. ${codigoPostal}, ${municipio.trim()}, ${estado.trim()}`;

    await supabaseAdmin
      .from("comercios")
      .update({ direccion: direccionFormateada })
      .eq("id", comercioId);

    return NextResponse.json({ domicilio: resultado, direccionFormateada });
  } catch (err) {
    return NextResponse.json({ error: err.message || "Error al guardar domicilio." }, { status: 500 });
  }
}