"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function Cupones() {
  const [cupones, setCupones] = useState([]);
  const [comercioId, setComercioId] = useState(null);
  const [infoSesion, setInfoSesion] = useState("Verificando sesión...");
  const [titulo, setTitulo] = useState("");
  const [cargando, setCargando] = useState(true);
  const [guardando, setGuardando] = useState(false);
  const [errorMsg, setErrorMsg] = useState("");

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  useEffect(() => {
    const inicializar = async () => {
      setCargando(true);
      setErrorMsg("");
      const supabase = getSupabase();
      if (!supabase) {
        setErrorMsg("Error: Faltan credenciales de Supabase en el servidor.");
        setCargando(false);
        return;
      }

      // 1. Revisar sesión actual
      const { data: { session } } = await supabase.auth.getSession();
      const user = session?.user;

      if (!user) {
        setInfoSesion("Sin sesión activa (rol: anon). Inicia sesión con comercio@viex.com.");
        setCargando(false);
        return;
      }

      // 2. Buscar el comercio vinculado (intenta usuario_id, user_id o primer comercio visible por RLS)
      const { data: comercios, error: errComercio } = await supabase
        .from("comercios")
        .select("*");

      if (errComercio) {
        setErrorMsg("Error al leer comercios: " + errComercio.message);
        setInfoSesion(`Usuario: ${user.email} | Sin acceso a comercios`);
      } else if (comercios && comercios.length > 0) {
        const mio =
          comercios.find(
            (c) =>
              c.usuario_id === user.id ||
              c.user_id === user.id ||
              c.email === user.email
          ) || comercios[0];

        setComercioId(mio.id);
        setInfoSesion(`Sesión: ${user.email} | Comercio: ${mio.nombre || mio.id}`);
      } else {
        setInfoSesion(`Sesión: ${user.email} | No se encontró registro en comercios`);
      }

      // 3. Cargar cupones
      const { data, error } = await supabase
        .from("cupones")
        .select("*")
        .order("created_at", { ascending: false });

      if (error) {
        setErrorMsg("Error al cargar cupones: " + error.message);
      } else {
        setCupones(data || []);
      }
      setCargando(false);
    };

    inicializar();
  }, []);

  async function crear(e) {
    e.preventDefault();
    if (!titulo.trim()) return;

    if (!comercioId) {
      setErrorMsg("Error: No hay un comercio_id válido asociado a tu sesión.");
      return;
    }

    setGuardando(true);
    setErrorMsg("");
    const supabase = getSupabase();
    if (!supabase) return;

    const nuevoCupon = {
      comercio_id: comercioId,
      titulo: titulo.trim(),
      codigo_qr: `VIEX-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
      activo: true,
    };

    const { data, error } = await supabase
      .from("cupones")
      .insert([nuevoCupon])
      .select()
      .single();

    if (error) {
      setErrorMsg(`Error al crear cupón (comercio_id: ${comercioId}): ${error.message}`);
    } else if (data) {
      setCupones([data, ...cupones]);
      setTitulo("");
    }
    setGuardando(false);
  }

  async function alternar(id, estadoActual) {
    setErrorMsg("");
    const supabase = getSupabase();
    if (!supabase) return;

    const nuevoEstado = !estadoActual;
    const { error } = await supabase
      .from("cupones")
      .update({ activo: nuevoEstado })
      .eq("id", id);

    if (error) {
      setErrorMsg("Error al actualizar estado: " + error.message);
    } else {
      setCupones(
        cupones.map((c) => (c.id === id ? { ...c, activo: nuevoEstado } : c))
      );
    }
  }

  async function borrar(id) {
    const confirmar = window.confirm("¿Estás seguro de que deseas eliminar este cupón?");
    if (!confirmar) return;

    setErrorMsg("");
    const supabase = getSupabase();
    if (!supabase) return;

    const { error } = await supabase
      .from("cupones")
      .delete()
      .eq("id", id);

    if (error) {
      setErrorMsg("Error al eliminar cupón: " + error.message);
    } else {
      setCupones(cupones.filter((c) => c.id !== id));
    }
  }

  return (
    <>
      <div className="flex justify-between items-center mb-6">
        <h1 className="text-2xl font-bold">Cupones y ofertas</h1>
        <span className="text-xs text-slate-500 bg-slate-100 px-3 py-1 rounded">
          {infoSesion}
        </span>
      </div>

      <form onSubmit={crear} className="flex gap-2 mb-6">
        <input
          className="border rounded p-2 flex-1"
          placeholder="Nuevo cupón"
          value={titulo}
          onChange={(e) => setTitulo(e.target.value)}
        />
        <button
          type="submit"
          disabled={guardando}
          className="bg-viex-blue text-white rounded px-4 disabled:bg-gray-400"
        >
          {guardando ? "Creando..." : "Crear"}
        </button>
      </form>

      {errorMsg && (
        <p className="text-sm font-medium text-red-500 mb-4">{errorMsg}</p>
      )}

      {cargando ? (
        <p className="text-slate-500">Cargando cupones...</p>
      ) : cupones.length === 0 ? (
        <p className="text-slate-500">No hay cupones registrados aún.</p>
      ) : (
        <ul className="space-y-2">
          {cupones.map((c) => (
            <li
              key={c.id}
              className="bg-white rounded shadow p-4 flex justify-between items-center"
            >
              <span>{c.titulo}</span>
              <div className="flex gap-4">
                <button
                  onClick={() => alternar(c.id, c.activo)}
                  className={
                    c.activo
                      ? "text-green-600 font-medium"
                      : "text-slate-400 font-medium"
                  }
                >
                  {c.activo ? "Activo" : "Inactivo"}
                </button>
                <button
                  onClick={() => borrar(c.id)}
                  className="text-red-500 hover:text-red-700 font-medium"
                >
                  Borrar
                </button>
              </div>
            </li>
          ))}
        </ul>
      )}
    </>
  );
}