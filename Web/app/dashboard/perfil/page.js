"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function Perfil() {
  const [comercios, setComercios] = useState([]);
  const [usuarioId, setUsuarioId] = useState(null);
  const [formulario, setFormulario] = useState({ nombre: "", giro: "", direccion: "" });
  const [editandoId, setEditandoId] = useState(null);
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
    const cargarPerfiles = async () => {
      const supabase = getSupabase();
      if (!supabase) return;

      const { data: { session } } = await supabase.auth.getSession();
      if (session?.user) {
        setUsuarioId(session.user.id);
        const esAdmin = session.user.email === "viexcomercio@gmail.com";
        
        let query = supabase.from("comercios").select("*").order("id", { ascending: true });
        
        if (!esAdmin) {
          query = query.eq("usuario_id", session.user.id);
        }
          
        const { data, error } = await query;
        if (!error && data) setComercios(data);
      }
      setCargandoDatos(false);
    };
    cargarPerfiles();
  }, []);

  const manejarCambio = (e) => setFormulario({ ...formulario, [e.target.name]: e.target.value });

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
    
    // Obtenemos el ID del usuario en el instante exacto de guardar
    const { data: { session } } = await supabase.auth.getSession();
    const userIdActual = session?.user?.id;

    if (!userIdActual) {
      setMensaje("Error: No pudimos detectar tu sesión activa.");
      setCargando(false);
      return;
    }

    const datosGuardar = {
      nombre: formulario.nombre.trim(),
      categoria: formulario.giro.trim(),
      direccion: formulario.direccion.trim(),
    };

    if (editandoId) {
      const { error } = await supabase.from("comercios").update(datosGuardar).eq("id", editandoId);
      if (error) {
        setMensaje(`Error al actualizar: ${error.message}`);
      } else {
        setComercios(comercios.map(c => c.id === editandoId ? { ...c, ...datosGuardar } : c));
        setMensaje("¡Negocio actualizado correctamente!");
        setEditandoId(null);
        setFormulario({ nombre: "", giro: "", direccion: "" });
      }
    } else {
      // Inserción forzando el usuario_id correcto
      const { data, error } = await supabase
        .from("comercios")
        .insert([{ ...datosGuardar, usuario_id: userIdActual }])
        .select()
        .single();
        
      if (error) {
        // AHORA SÍ TE MOSTRARÁ EL ERROR EN PANTALLA
        setMensaje(`Error de base de datos: ${error.message}`);
      } else if (data) {
        setComercios([...comercios, data]);
        setMensaje("¡Negocio agregado correctamente!");
        setFormulario({ nombre: "", giro: "", direccion: "" });
      }
    }
    setCargando(false);
  };

  const editar = (comercio) => {
    setEditandoId(comercio.id);
    setFormulario({ nombre: comercio.nombre || "", giro: comercio.categoria || "", direccion: comercio.direccion || "" });
    setMensaje("");
    window.scrollTo({ top: 0, behavior: "smooth" });
  };

  const borrar = async (id) => {
    if (!window.confirm("¿Estás seguro de eliminar este negocio?")) return;
    const supabase = getSupabase();
    const { error } = await supabase.from("comercios").delete().eq("id", id);
    if (!error) setComercios(comercios.filter(c => c.id !== id));
  };

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Mis Negocios</h1>
      <form onSubmit={guardar} className="bg-white rounded-xl shadow p-6 mb-8 max-w-2xl border-t-4 border-viex-blue">
        <h2 className="text-lg font-semibold mb-4 text-slate-800">{editandoId ? "Editar negocio" : "Agregar nuevo negocio"}</h2>
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4 mb-4">
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nombre</label>
            <input name="nombre" value={formulario.nombre} onChange={manejarCambio} className="w-full border rounded p-2" />
          </div>
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Giro</label>
            <input name="giro" value={formulario.giro} onChange={manejarCambio} className="w-full border rounded p-2" />
          </div>
        </div>
        <div className="mb-4">
          <label className="block text-sm font-medium text-slate-700 mb-1">Dirección completa</label>
          <input name="direccion" value={formulario.direccion} onChange={manejarCambio} className="w-full border rounded p-2" />
        </div>
        {mensaje && (
          <p className={`text-sm font-medium mb-4 p-2 rounded ${mensaje.includes("Error") ? "bg-red-100 text-red-700" : "bg-green-100 text-green-700"}`}>
            {mensaje}
          </p>
        )}
        <div className="flex gap-2">
          <button type="submit" disabled={cargando} className="bg-viex-blue text-white rounded px-4 py-2 font-medium disabled:bg-gray-400">
            {cargando ? "Guardando..." : editandoId ? "Guardar cambios" : "Registrar negocio"}
          </button>
          {editandoId && <button type="button" onClick={() => {setEditandoId(null); setFormulario({nombre:"", giro:"", direccion:""})}} className="bg-slate-200 text-slate-700 rounded px-4 py-2 font-medium">Cancelar</button>}
        </div>
      </form>

      <h2 className="text-xl font-bold mb-4">Negocios registrados</h2>
      {cargandoDatos ? <p className="text-slate-500">Cargando...</p> : comercios.length === 0 ? <p className="text-slate-500 p-4 border rounded">No tienes negocios registrados aún.</p> : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {comercios.map((comercio) => (
            <div key={comercio.id} className="bg-white rounded-xl shadow p-5 border-l-4 border-slate-800 flex flex-col justify-between">
              <div>
                <h3 className="text-lg font-bold text-slate-800">{comercio.nombre}</h3>
                <span className="inline-block bg-blue-100 text-blue-800 text-xs px-2 py-1 rounded mt-1 mb-3 font-medium">{comercio.categoria || "Sin giro"}</span>
                <p className="text-sm text-slate-600 mb-4">{comercio.direccion}</p>
              </div>
              <div className="flex gap-3 mt-auto pt-4 border-t">
                <button onClick={() => editar(comercio)} className="text-sm font-medium text-viex-blue hover:underline">Editar</button>
                <button onClick={() => borrar(comercio.id)} className="text-sm font-medium text-red-500 hover:underline">Borrar</button>
              </div>
            </div>
          ))}
        </div>
      )}
    </>
  );
}