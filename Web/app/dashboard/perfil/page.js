"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function Perfil() {
  const [comercioId, setComercioId] = useState(null);
  const [usuarioId, setUsuarioId] = useState(null);
  const [formulario, setFormulario] = useState({
    nombre: "",
    giro: "",
    direccion: "",
  });

  const [cargandoDatos, setCargandoDatos] = useState(true);
  const [cargando, setCargando] = useState(false);
  const [mensaje, setMensaje] = useState("");

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  useEffect(() => {
    const cargarPerfil = async () => {
      const supabase = getSupabase();
      if (!supabase) {
        setCargandoDatos(false);
        return;
      }

      const { data: { user } } = await supabase.auth.getUser();
      if (user) {
        setUsuarioId(user.id);
        const { data: comercio } = await supabase
          .from("comercios")
          .select("*")
          .limit(1)
          .maybeSingle();

        if (comercio) {
          setComercioId(comercio.id);
          setFormulario({
            nombre: comercio.nombre || "",
            giro: comercio.categoria || "",
            direccion: comercio.direccion || "",
          });
        }
      }
      setCargandoDatos(false);
    };

    cargarPerfil();
  }, []);

  const manejarCambio = (e) => {
    setFormulario({ ...formulario, [e.target.name]: e.target.value });
  };

  const guardar = async (e) => {
    e.preventDefault();
    setCargando(true);
    setMensaje("");

    if (!formulario.nombre.trim() || !formulario.direccion.trim()) {
      setMensaje("Error: El nombre y la dirección son obligatorios.");
      setCargando(false);
      return;
    }

    const supabase = getSupabase();
    if (!supabase) {
      setMensaje("Error: Faltan las credenciales de Supabase en el servidor.");
      setCargando(false);
      return;
    }

    const datosGuardar = {
      nombre: formulario.nombre.trim(),
      categoria: formulario.giro.trim(),
      direccion: formulario.direccion.trim(),
    };

    let errorGuardado = null;

    if (comercioId) {
      const { error } = await supabase
        .from("comercios")
        .update(datosGuardar)
        .eq("id", comercioId);
      errorGuardado = error;
    } else {
      const { data, error } = await supabase
        .from("comercios")
        .insert([usuarioId ? { ...datosGuardar, usuario_id: usuarioId } : datosGuardar])
        .select()
        .single();
      errorGuardado = error;
      if (data) setComercioId(data.id);
    }

    if (errorGuardado) {
      setMensaje("Error al guardar en Supabase: " + errorGuardado.message);
    } else {
      setMensaje("¡Datos guardados correctamente!");
    }

    setCargando(false);
  };

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Perfil del negocio</h1>
      {cargandoDatos ? (
        <p className="text-slate-500">Cargando información del comercio...</p>
      ) : (
        <form onSubmit={guardar} className="bg-white rounded-xl shadow p-6 space-y-4 max-w-lg">
          <input
            name="nombre"
            value={formulario.nombre}
            onChange={manejarCambio}
            className="w-full border rounded p-2"
            placeholder="Nombre del negocio"
          />
          <input
            name="giro"
            value={formulario.giro}
            onChange={manejarCambio}
            className="w-full border rounded p-2"
            placeholder="Giro (restaurante, hotel, artesanías)"
          />
          <input
            name="direccion"
            value={formulario.direccion}
            onChange={manejarCambio}
            className="w-full border rounded p-2"
            placeholder="Dirección"
          />

          {mensaje && (
            <p className={`text-sm font-medium ${mensaje.includes("Error") ? "text-red-500" : "text-green-600"}`}>
              {mensaje}
            </p>
          )}

          <button
            type="submit"
            disabled={cargando}
            className="bg-viex-blue text-white rounded px-4 py-2 w-full disabled:bg-gray-400"
          >
            {cargando ? "Guardando..." : "Guardar"}
          </button>
        </form>
      )}
    </>
  );
}