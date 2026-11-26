import { NextResponse } from "next/server";

export async function POST(request) {
  try {
    const { lat, lon } = await request.json();

    if (
      typeof lat !== "number" ||
      typeof lon !== "number" ||
      lat < -90 ||
      lat > 90 ||
      lon < -180 ||
      lon > 180
    ) {
      return NextResponse.json({ error: "Coordenadas inválidas." }, { status: 400 });
    }

    const apiKey = process.env.GEOAPIFY_SERVER_KEY;
    if (!apiKey) {
      return NextResponse.json({ error: "Falta GEOAPIFY_SERVER_KEY en el servidor." }, { status: 500 });
    }

    const url = `https://api.geoapify.com/v1/geocode/reverse?lat=${lat}&lon=${lon}&format=json&limit=1&lang=es&apiKey=${apiKey}`;
    const res = await fetch(url);

    if (!res.ok) {
      return NextResponse.json({ error: "No se pudo consultar Geoapify." }, { status: 502 });
    }

    const data = await res.json();
    const lugar = data.results?.[0] || null;

    if (!lugar) {
      return NextResponse.json({ sugerencia: null });
    }

    return NextResponse.json({
      sugerencia: {
        calle: lugar.street || "",
        numeroExterior: lugar.housenumber || "",
        colonia: lugar.suburb || lugar.district || "",
        codigoPostal: lugar.postcode || "",
        municipio: lugar.city || lugar.county || "",
        estado: lugar.state || "",
        confianza: lugar.rank?.confidence ?? null,
      },
    });
  } catch (err) {
    return NextResponse.json({ error: "Error interno al geocodificar." }, { status: 500 });
  }
}