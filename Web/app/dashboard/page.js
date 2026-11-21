"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";
import Link from "next/link";

export default function Resumen() {
  const [cargando, setCargando] = useState(true);
  const [usuarioEmail, setUsuarioEmail] = useState("");
  const [estadisticas, setEstadisticas] = useState({
    negocios: 0,
    totalCupones: 0,
    cuponesActivos: 0,
  });
  const [cuponesRecientes, setCuponesRecientes] = useState([]);

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  useEffect(() => {
    const cargarResumen = async () => {
      const supabase = getSupabase();
      if (!supabase) return;

      const { data: { session } } = await supabase.auth.getSession();
      const user = session?.user;

      if (!user) {
        setCargando(false);
        return;
      }

      setUsuarioEmail(user.email);

      // 1. Consultar los negocios del usuario
      const { data: comercios } = await supabase.from("comercios").select("*");
      
      let misComercios = [];
      if (comercios) {
        misComercios = comercios.filter(
          (c) => c.usuario_id === user.id || c.user_id === user.id || c.email === user.email
        );
      }

      if (misComercios.length === 0) {
        setCargando(false);
        return;
      }

      // 2. Extraer los IDs de los negocios para buscar sus cupones
      const comercioIds = misComercios.map((c) => c.id);

      // 3. Consultar todos los cupones vinculados a esos negocios
      const { data: cupones } = await supabase
        .from("cupones")
        .select("*")
        .in("comercio_id", comercioIds)
        .order("created_at", { ascending: false });

      const listaCupones = cupones || [];
      const activos = listaCupones.filter((c) => c.activo).length;

      setEstadisticas({
        negocios: misComercios.length,
        totalCupones: listaCupones.length,
        cuponesActivos: activos,
      });

      // Guardar solo los últimos 4 cupones para la tabla de actividad reciente
      setCuponesRecientes(listaCupones.slice(0, 4));
      setCargando(false);
    };

    cargarResumen();
  }, []);

  return (
    <>
      <div className="mb-8">
        <h1 className="text-2xl font-bold text-slate-800">Resumen general</h1>
        <p className="text-slate-500">
          Hola{usuarioEmail ? `, ${usuarioEmail}` : ""}. Aquí está el estado de tus negocios.
        </p>
      </div>

      {cargando ? (
        <p className="text-slate-500">Calculando métricas...</p>
      ) : (
        <>
          {/* Tarjetas de métricas (KPIs) */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6 mb-8">
            <div className="bg-white rounded-xl shadow p-6 border-t-4 border-slate-800">
              <h3 className="text-sm font-medium text-slate-500 mb-1">Negocios registrados</h3>
              <p className="text-3xl font-bold text-slate-800">{estadisticas.negocios}</p>
            </div>
            
            <div className="bg-white rounded-xl shadow p-6 border-t-4 border-viex-blue">
              <h3 className="text-sm font-medium text-slate-500 mb-1">Total de cupones</h3>
              <p className="text-3xl font-bold text-slate-800">{estadisticas.totalCupones}</p>
            </div>

            <div className="bg-white rounded-xl shadow p-6 border-t-4 border-green-500">
              <h3 className="text-sm font-medium text-slate-500 mb-1">Cupones activos</h3>
              <p className="text-3xl font-bold text-slate-800">{estadisticas.cuponesActivos}</p>
            </div>
          </div>

          {/* Actividad reciente */}
          <div className="bg-white rounded-xl shadow p-6 max-w-4xl">
            <div className="flex justify-between items-center mb-4">
              <h2 className="text-lg font-bold text-slate-800">Cupones recientes</h2>
              <Link href="/dashboard/cupones" className="text-sm font-medium text-viex-blue hover:underline">
                Ver todos
              </Link>
            </div>

            {cuponesRecientes.length === 0 ? (
              <p className="text-slate-500 text-sm py-4 border-t">No has creado cupones aún.</p>
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full text-left text-sm">
                  <thead className="bg-slate-50 text-slate-600 border-b border-t">
                    <tr>
                      <th className="px-4 py-3 font-medium">Título del cupón</th>
                      <th className="px-4 py-3 font-medium">Código QR</th>
                      <th className="px-4 py-3 font-medium">Estado</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y">
                    {cuponesRecientes.map((cupon) => (
                      <tr key={cupon.id} className="hover:bg-slate-50">
                        <td className="px-4 py-3 font-medium text-slate-800">{cupon.titulo}</td>
                        <td className="px-4 py-3 font-mono text-xs text-slate-500">{cupon.codigo_qr}</td>
                        <td className="px-4 py-3">
                          <span
                            className={`px-2 py-1 rounded text-xs font-medium ${
                              cupon.activo ? "bg-green-100 text-green-700" : "bg-slate-100 text-slate-600"
                            }`}
                          >
                            {cupon.activo ? "Activo" : "Inactivo"}
                          </span>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </>
      )}
    </>
  );
}