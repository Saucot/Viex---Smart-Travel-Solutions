import { validateGeneratedItinerary } from "./index.ts";

function assert(condition: boolean, message: string) {
  if (!condition) throw new Error(message);
}

const sourceItinerary = {
  destino: "Torreón",
  presupuesto: 1500,
  fecha_inicio: "2026-10-20",
  fecha_fin: "2026-10-20",
};

const validGeneratedItinerary = {
  destino: "Torreon",
  presupuesto_maximo: 1500,
  dias: [
    {
      dia: 1,
      actividades: [
        {
          nombre: "Museo de la Revolución",
          categoria: "cultura",
          costo_estimado: 120,
          descripcion: "Visita cultural.",
          ubicacion: {
            nombre_lugar: "Museo de la Revolución",
            direccion: "Centro de Torreón",
          },
        },
      ],
    },
  ],
  costo_total_estimado: 120,
};

Deno.test("acepta un itinerario válido dentro del presupuesto", () => {
  const result = validateGeneratedItinerary(validGeneratedItinerary, sourceItinerary);
  assert(result.ok, "El itinerario válido fue rechazado");
});

Deno.test("rechaza un itinerario que excede el presupuesto", () => {
  const result = validateGeneratedItinerary(
    { ...validGeneratedItinerary, costo_total_estimado: 1600 },
    sourceItinerary,
  );
  assert(!result.ok, "Se aceptó un costo superior al presupuesto");
});

Deno.test("rechaza un destino diferente al solicitado", () => {
  const result = validateGeneratedItinerary(
    { ...validGeneratedItinerary, destino: "Lerdo" },
    sourceItinerary,
  );
  assert(!result.ok, "Se aceptó un destino diferente");
});

Deno.test("rechaza un costo total que no coincide con las actividades", () => {
  const result = validateGeneratedItinerary(
    { ...validGeneratedItinerary, costo_total_estimado: 100 },
    sourceItinerary,
  );
  assert(!result.ok, "Se aceptó un total inconsistente");
});

Deno.test("rechaza una cantidad de días que no coincide con las fechas", () => {
  const result = validateGeneratedItinerary(
    {
      ...validGeneratedItinerary,
      dias: [
        ...validGeneratedItinerary.dias,
        { dia: 2, actividades: [] },
      ],
    },
    sourceItinerary,
  );
  assert(!result.ok, "Se aceptó una cantidad de días incorrecta");
});
