"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function Experiencias() {
  const [comercios, setComercios] = useState([]);
  const [comercioId, setComercioId] = useState("");
  const [esAdmin, setEsAdmin] = useState(false);

  const [experiencias, setExperiencias] = useState([]);

  // Campos alineados con la tabla public.experiencias
  const [titulo, setTitulo] = useState("");
  const [descripcion, setDescripcion] = useState("");
  const [costoEstimado, setCostoEstimado] = useState("");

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
      if (!supabase) return;

      const { data: { session } } = await supabase.auth.getSession();
      const user = session?.user;

      if (!user) {
        setCargando(false);
        return;
      }

      const admin = user.email === "viexcomercio@gmail.com";
      setEsAdmin(admin);

      let queryComercios = supabase
        .from("comercios")
        .select("id, nombre, activo")
        .order("nombre", { ascending: true });

      if (!admin) {
        queryComercios = queryComercios.or(`usuario_id.eq.${user.id},auth_id.eq.${user.id}`);
      }

      const { data: misComercios } = await queryComercios;

      if (misComercios && misComercios.length > 0) {
        setComercios(misComercios);
        setComercioId(misComercios[0].id);
      } else {
        setCargando(false);
      }
    };

    inicializar();
  }, []);

  useEffect(() => {
    if (!comercioId) return;

    const cargarExperiencias = async () => {
      setCargando(true);
      setErrorMsg("");
      const supabase = getSupabase();
      if (!supabase) return;

      const { data, error } = await supabase
        .from("experiencias")
        .select("*")
        .eq("comercio_id", comercioId)
        .order("created_at", { ascending: false });

      if (error) {
        setErrorMsg(`Error cargando experiencias: ${error.message}`);
      } else {
        setExperiencias(data || []);
      }
      setCargando(false);
    };

    cargarExperiencias();
  }, [comercioId]);

  async function crearExperiencia(e) {
    e.preventDefault();
    if (!titulo.trim() || !descripcion.trim() || !comercioId) {
      setErrorMsg("Completa el título y la descripción de la experiencia.");
      return;
    }

    const costoNum = costoEstimado === "" ? 0 : parseFloat(costoEstimado);
    if (isNaN(costoNum) || costoNum < 0) {
      setErrorMsg("Ingresa un costo estimado válido (0 si es gratuita).");
      return;
    }

    setGuardando(true);
    setErrorMsg("");
    const supabase = getSupabase();

    const nuevaExperiencia = {
      comercio_id: comercioId,
      titulo: titulo.trim(),
      descripcion: descripcion.trim(),
      costo_estimado: costoNum,
      activo: true,
    };

    const { data, error } = await supabase
      .from("experiencias")
      .insert([nuevaExperiencia])
      .select()
      .single();

    if (error) {
      setErrorMsg(`Error al guardar la experiencia: ${error.message}`);
    } else if (data) {
      setExperiencias([data, ...experiencias]);
      setTitulo("");
      setDescripcion("");
      setCostoEstimado("");
    }
    setGuardando(false);
  }

  async function alternarEstado(id, estadoActual) {
    const supabase = getSupabase();
    const nuevoEstado = !estadoActual;
    const { error } = await supabase
      .from("experiencias")
      .update({ activo: nuevoEstado })
      .eq("id", id);

    if (!error) {
      setExperiencias(
        experiencias.map((exp) => (exp.id === id ? { ...exp, activo: nuevoEstado } : exp))
      );
    } else {
      setErrorMsg(`Error al actualizar estado: ${error.message}`);
    }
  }

  async function borrarExperiencia(id) {
    if (!window.confirm("¿Seguro que deseas eliminar esta experiencia?")) return;
    const supabase = getSupabase();
    const { error } = await supabase.from("experiencias").delete().eq("id", id);

    if (!error) {
      setExperiencias(experiencias.filter((exp) => exp.id !== id));
    } else {
      setErrorMsg(`Error al eliminar: ${error.message}`);
    }
  }

  return (
    <>
      <div className="flex flex-col md:flex-row justify-between md:items-center gap-3 mb-6">
        <div>
          <h1 className="text-2xl font-bold text-slate-800">Experiencias del negocio</h1>
          <p className="text-sm text-slate-500">
            Publica actividades, recorridos o paquetes especiales para que los turistas los agreguen a su itinerario.
          </p>
        </div>

        {comercios.length > 0 ? (
          <div className="flex items-center gap-2">
            <span className="text-xs font-medium text-slate-500">
              {esAdmin ? "Administrar comercio:" : "Comercio:"}
            </span>
            <select
              value={comercioId}
              onChange={(e) => setComercioId(e.target.value)}
              className="text-xs text-slate-700 bg-slate-100 px-3 py-1.5 rounded border font-medium"
            >
              {comercios.map((com) => (
                <option key={com.id} value={com.id}>
                  {com.nombre} {!com.activo ? "(Inactivo)" : ""}
                </option>
              ))}
            </select>
          </div>
        ) : (
          <span className="text-xs text-slate-500 bg-slate-100 px-3 py-1 rounded border">
            {cargando ? "Verificando sesión..." : "Registra un negocio en tu Perfil primero."}
          </span>
        )}
      </div>

      {/* Formulario de alta */}
      <form
        onSubmit={crearExperiencia}
        className="bg-white border rounded-lg p-5 mb-6 shadow-sm space-y-4"
      >
        <h2 className="text-base font-bold text-slate-800">Nueva experiencia</h2>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
          <div className="md:col-span-2">
            <label className="block text-xs font-semibold text-slate-600 mb-1">
              Título de la experiencia *
            </label>
            <input
              className="border rounded p-2 w-full text-sm"
              placeholder="Ej. Cata guiada de café de especialidad y repostería"
              value={titulo}
              onChange={(e) => setTitulo(e.target.value)}
            />
          </div>

          <div>
            <label className="block text-xs font-semibold text-slate-600 mb-1">
              Costo estimado (MXN) *
            </label>
            <input
              type="number"
              min="0"
              step="0.01"
              className="border rounded p-2 w-full text-sm"
              placeholder="0 = Gratuita"
              value={costoEstimado}
              onChange={(e) => setCostoEstimado(e.target.value)}
            />
          </div>
        </div>

        <div>
          <label className="block text-xs font-semibold text-slate-600 mb-1">
            Descripción *
          </label>
          <textarea
            rows={3}
            className="border rounded p-2 w-full text-sm"
            placeholder="Describe en qué consiste la experiencia, qué incluye y horarios..."
            value={descripcion}
            onChange={(e) => setDescripcion(e.target.value)}
          />
        </div>

        <div className="flex justify-end">
          <button
            type="submit"
            disabled={guardando || !comercioId}
            className="bg-viex-blue text-white rounded px-6 py-2 text-sm font-medium hover:opacity-95 disabled:bg-gray-400"
          >
            {guardando ? "Publicando..." : "Publicar experiencia"}
          </button>
        </div>
      </form>

      {errorMsg && (
        <div className="bg-red-100 border-l-4 border-red-500 text-red-700 p-3 rounded mb-6 text-sm font-medium">
          {errorMsg}
        </div>
      )}

      {/* Listado de experiencias */}
      {cargando ? (
        <p className="text-slate-500">Cargando experiencias...</p>
      ) : experiencias.length === 0 ? (
        <p className="text-slate-500 bg-slate-50 p-4 rounded border">
          Este comercio aún no tiene experiencias publicadas.
        </p>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {experiencias.map((exp) => (
            <div
              key={exp.id}
              className="bg-white rounded-lg shadow-sm border border-l-4 border-l-viex-blue p-4 flex flex-col justify-between gap-4"
            >
              <div>
                <div className="flex justify-between items-start gap-2 mb-1">
                  <h3 className="font-bold text-slate-800 text-lg">{exp.titulo}</h3>
                  <span className="text-xs font-bold bg-blue-50 text-blue-700 border border-blue-200 px-2.5 py-1 rounded whitespace-nowrap">
                    {Number(exp.costo_estimado) === 0
                      ? "Gratuita"
                      : `$${Number(exp.costo_estimado).toFixed(2)} MXN`}
                  </span>
                </div>

                <p className="text-sm text-slate-600 mt-2 whitespace-pre-line">
                  {exp.descripcion}
                </p>
              </div>

              <div className="flex justify-between items-center pt-3 border-t">
                <button
                  onClick={() => alternarEstado(exp.id, exp.activo)}
                  className={`px-3 py-1 text-xs font-semibold rounded ${
                    exp.activo
                      ? "bg-green-100 text-green-700 hover:bg-green-200"
                      : "bg-slate-200 text-slate-600 hover:bg-slate-300"
                  }`}
                >
                  {exp.activo ? "Activa" : "Inactiva"}
                </button>

                <button
                  onClick={() => borrarExperiencia(exp.id)}
                  className="text-red-500 hover:text-red-700 font-medium text-xs underline"
                >
                  Eliminar
                </button>
              </div>
            </div>
          ))}
        </div>
      )}
    </>
  );
}