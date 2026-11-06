const stats = [
  { label: "Cupones activos", value: 3 },
  { label: "Cupones canjeados", value: 12 },
  { label: "Visitas al negocio", value: 48 },
];

export default function Resumen() {
  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Resumen</h1>
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {stats.map((s) => (
          <div key={s.label} className="bg-white rounded-xl shadow p-6">
            <p className="text-sm text-slate-500">{s.label}</p>
            <p className="text-3xl font-bold text-viex-blue">{s.value}</p>
          </div>
        ))}
      </div>
      <p className="text-xs text-slate-400 mt-4">Datos de ejemplo. Se conectarán a Supabase en el Sprint 7.</p>
    </>
  );
}
