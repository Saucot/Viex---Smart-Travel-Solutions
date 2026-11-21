"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function Perfil() {
  const [comercios, setComercios] = useState([]);
  const [usuarioId, setUsuarioId] = useState(null);
  
  const [formulario, setFormulario] = useState({
    nombre: "",
    giro: "",
    direccion: "",
  });
  
  const [editandoId, setEditandoId] = useState(null); // Para saber si estamos editando uno existente
  const [cargandoDatos, setCargandoDatos] = useState(true);
  const [cargando, setCargando] = useState(false);
  const [mensaje, setMensaje] = useState("");

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  // Cargar todos los comercios al inicio
  useEffect(() => {
    const cargarPerfiles = async () => {
      const supabase = getSupabase();
      if (!supabase) return;

      const { data: { session } } = await supabase.auth.getSession();
      if (session?.user) {
        setUsuarioId(session.user.id);
        
        // Cargar todos los negocios asociados a este usuario
        const { data, error } = await supabase
          .from("comercios")
          .select("*")
          .order("id", { ascending: true });
          
        if (!error && data) {
          setComercios(data);
        }
      }
      setCargandoDatos(false);
    };

    cargarPerfiles();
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

    if (editandoId) {
      // Actualizar negocio existente
      const { error } = await supabase.from("comercios").update(datosGuardar).eq("id", editandoId);
      if (!error) {
        setComercios(comercios.map(c => c.id === editandoId ? { ...c, ...datosGuardar } : c));
        setMensaje("¡Negocio actualizado correctamente!");
        setEditandoId(null);
        setFormulario({ nombre: "", giro: "", direccion: "" });
      } else {
        setMensaje("Error al actualizar: " + error.message);
      }
    } else {
      // Crear negocio nuevo (intentamos usar usuario_id o user_id según como esté tu BD)
      const { data, error } = await supabase
        .from("comercios")
        .insert([{ ...datosGuardar, usuario_id: usuarioId }])
        .select()
        .single();
        
      if (!error && data) {
        setComercios([...comercios, data]);
        setMensaje("¡Negocio agregado correctamente!");
        setFormulario({ nombre: "", giro: "", direccion: "" });
      } else {
        setMensaje("Error al crear: " + error?.message);
      }
    }
    setCargando(false);
  };

  const editar = (comercio) => {
    setEditandoId(comercio.id);
    setFormulario({
      nombre: comercio.nombre || "",
      giro: comercio.categoria || "",
      direccion: comercio.direccion || "",
    });
    setMensaje("");
    window.scrollTo({ top: 0, behavior: "smooth" }); // Sube la pantalla al formulario
  };

  const borrar = async (id) => {
    const confirmar = window.confirm("¿Estás seguro de eliminar este negocio? (Si tiene cupones, podrían borrarse también)");
    if (!confirmar) return;
    
    setMensaje("");
    const supabase = getSupabase();
    const { error } = await supabase.from("comercios").delete().eq("id", id);
    
    if (error) {
      setMensaje("Error al borrar (revisa permisos): " + error.message);
    } else {
      setComercios(comercios.filter(c => c.id !== id));
      setMensaje("Negocio eliminado.");
    }
  };

  const cancelarEdicion = () => {
    setEditandoId(null);
    setFormulario({ nombre: "", giro: "", direccion: "" });
    setMensaje("");
  };

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Mis Negocios</h1>
      
      {/* FORMULARIO (Crear o Editar) */}
      <form onSubmit={guardar} className="bg-white rounded-xl shadow p-6 mb-8 max-w-2xl border-t-4 border-viex-blue">
        <h2 className="text-lg font-semibold mb-4 text-slate-800">
          {editandoId ? "Editar negocio" : "Agregar nuevo negocio"}
        </h2>
        
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4 mb-4">
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nombre</label>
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
              placeholder="Ej. Restaurante, Hotel..."
            />
          </div>
        </div>
        
        <div className="mb-4">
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
          <p className={`text-sm font-medium mb-4 p-2 rounded ${mensaje.includes("Error") ? "bg-red-50 text-red-600" : "bg-green-50 text-green-700"}`}>
            {mensaje}
          </p>
        )}

        <div className="flex gap-2">
          <button type="submit" disabled={cargando} className="bg-viex-blue text-white rounded px-4 py-2 font-medium disabled:bg-gray-400">
            {cargando ? "Guardando..." : editandoId ? "Guardar cambios" : "Registrar negocio"}
          </button>
          
          {editandoId && (
            <button type="button" onClick={cancelarEdicion} className="bg-slate-200 text-slate-700 rounded px-4 py-2 font-medium hover:bg-slate-300">
              Cancelar
            </button>
          )}
        </div>
      </form>

      {/* LISTA DE NEGOCIOS REGISTRADOS */}
      <h2 className="text-xl font-bold mb-4">Negocios registrados</h2>
      
      {cargandoDatos ? (
        <p className="text-slate-500">Cargando negocios...</p>
      ) : comercios.length === 0 ? (
        <p className="text-slate-500 bg-slate-50 p-4 rounded border">No tienes negocios registrados aún.</p>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {comercios.map((comercio) => (
            <div key={comercio.id} className="bg-white rounded-xl shadow p-5 border-l-4 border-slate-800 flex flex-col justify-between">
              <div>
                <h3 className="text-lg font-bold text-slate-800">{comercio.nombre}</h3>
                <span className="inline-block bg-blue-100 text-blue-800 text-xs px-2 py-1 rounded mt-1 mb-3 font-medium">
                  {comercio.categoria || "Sin giro"}
                </span>
                <p className="text-sm text-slate-600 mb-4">{comercio.direccion}</p>
              </div>
              
              <div className="flex gap-3 mt-auto pt-4 border-t">
                <button 
                  onClick={() => editar(comercio)} 
                  className="text-sm font-medium text-viex-blue hover:underline"
                >
                  Editar
                </button>
                <button 
                  onClick={() => borrar(comercio.id)} 
                  className="text-sm font-medium text-red-500 hover:text-red-700 hover:underline"
                >
                  Borrar
                </button>
              </div>
            </div>
          ))}
        </div>
      )}
    </>
  );
}