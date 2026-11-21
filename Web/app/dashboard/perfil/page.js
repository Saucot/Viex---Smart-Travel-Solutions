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
  
  // Controla si mostramos el formulario o la tarjeta visual del comercio
  const [modoEdicion, setModoEdicion] = useState(true);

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

      const { data: { session } } = await supabase.auth.getSession();
      const user = session?.user;

      if (user) {
        setUsuarioId(user.id);
        const { data: comercios } = await supabase.from("comercios").select("*");
        
        if (comercios && comercios.length > 0) {
          const mio = comercios.find(
            (c) => c.usuario_id === user.id || c.user_id === user.id || c.email === user.email
          ) || comercios[0];
          
          if (mio) {
            setComercioId(mio.id);
            setFormulario({
              nombre: mio.nombre || "",
              giro: mio.categoria || "",
              direccion: mio.direccion || "",
            });
            // Si el comercio ya tiene nombre guardado, mostramos directamente la vista de tarjeta
            if (mio.nombre) setModoEdicion(false);
          }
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
    const datosGuardar = {
      nombre: formulario.nombre.trim(),
      categoria: formulario.giro.trim(),
      direccion: formulario.direccion.trim(),
    };

    let errorGuardado = null;

    if (comercioId) {
      const { error } = await supabase.from("comercios").update(datosGuardar).eq("id", comercioId);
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
      setModoEdicion(false); // Cambia automáticamente a la vista de tarjeta registrada
    }

    setCargando(false);
  };

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Perfil del negocio</h1>
      
      {cargandoDatos ? (
        <p className="text-slate-500">Cargando información del comercio...</p>
      ) : modoEdicion ? (
        // VISTA DE EDICIÓN (FORMULARIO)
        <form onSubmit={guardar} className="bg-white rounded-xl shadow p-6 space-y-4 max-w-lg">
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nombre del negocio</label>
            <input
              name="nombre"
              value={formulario.nombre}
              onChange={manejarCambio}
              className="w-full border rounded p-2"
              placeholder="Ej. Hotel Paraíso"
            />
          </div>
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Giro</label>
            <input
              name="giro"
              value={formulario.giro}
              onChange={manejarCambio}
              className="w-full border rounded p-2"
              placeholder="Ej. Restaurante, Hotel, Artesanías"
            />
          </div>
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Dirección completa</label>
            <input
              name="direccion"
              value={formulario.direccion}
              onChange={manejarCambio}
              className="w-full border rounded p-2"
              placeholder="Ej. Av. Morelos 123, Centro"
            />
          </div>

          {mensaje && (
            <p className={`text-sm font-medium ${mensaje.includes("Error") ? "text-red-500" : "text-green-600"}`}>
              {mensaje}
            </p>
          )}

          <div className="flex gap-2 pt-2">
            <button
              type="submit"
              disabled={cargando}
              className="bg-viex-blue text-white rounded px-4 py-2 flex-1 disabled:bg-gray-400 font-medium"
            >
              {cargando ? "Guardando..." : "Guardar perfil"}
            </button>
            {/* Botón para cancelar si ya existen datos previos */}
            {comercioId && formulario.nombre && (
              <button
                type="button"
                onClick={() => setModoEdicion(false)}
                className="bg-slate-200 text-slate-700 rounded px-4 py-2 font-medium hover:bg-slate-300"
              >
                Cancelar
              </button>
            )}
          </div>
        </form>
      ) : (
        // VISTA DE LECTURA (TARJETA DE NEGOCIO REGISTRADO)
        <div className="bg-white rounded-xl shadow p-6 max-w-lg border-l-4 border-viex-blue">
          <div className="mb-4">
            <h2 className="text-xl font-bold text-slate-800">{formulario.nombre}</h2>
            <span className="inline-block bg-blue-100 text-blue-800 text-xs px-2 py-1 rounded mt-1 font-medium">
              {formulario.giro}
            </span>
          </div>
          
          <div className="mb-6">
            <p className="text-sm text-slate-500 font-semibold">Dirección</p>
            <p className="text-slate-700">{formulario.direccion}</p>
          </div>

          {mensaje && (
            <p className="text-sm font-medium text-green-600 mb-4 bg-green-50 p-2 rounded">
              {mensaje}
            </p>
          )}

          <button
            onClick={() => {
              setMensaje("");
              setModoEdicion(true);
            }}
            className="bg-slate-800 text-white rounded px-4 py-2 w-full font-medium hover:bg-slate-700"
          >
            Editar información
          </button>
        </div>
      )}
    </>
  );
}