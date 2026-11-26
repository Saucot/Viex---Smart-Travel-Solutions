import { NextResponse } from "next/server";
import { createClient } from "@supabase/supabase-js";

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
);

export async function GET(request, { params }) {
  const { cp } = await params;

  if (!/^\d{5}$/.test(cp)) {
    return NextResponse.json(
      { error: "El código postal debe tener exactamente 5 dígitos." },
      { status: 400 }
    );
  }

  const { data, error } = await supabase
    .from("sepomex_asentamientos")
    .select("id, codigo_postal, asentamiento, tipo, municipio, estado, ciudad")
    .eq("codigo_postal", cp)
    .order("asentamiento", { ascending: true });

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  return NextResponse.json({ resultados: data || [] });
}