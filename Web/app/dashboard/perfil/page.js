"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";
import SelectorUbicacion from "../../../components/SelectorUbicacion";

const UBICACION_VACIA = {
  codigoPostal: "",
  asentamientoId: null,
  colonia: "",
  municipio: "",
  estado: "",
  calle: "",
  numeroExterior: "",
  numeroInterior: "",
  referencias: "",
  latitud: null,
  longitud: null,
};

export default function Perfil() {
  const [comercios, setComercios] = useState([]);
  const [domiciliosMap, setDomiciliosMap] = useState({});
  const [formulario, setFormulario] = useState({ nombre: "", giro: "" });
  const [ubicacion, setUbicacion] = useState(UBICACION_VACIA);
  const [resetKey, setResetKey] = useState(0);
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
        const esAdmin = session.user.email === "viexcomercio@gmail.com";

        let query = supabase.from("comercios").select("*").order("id", { ascending: true });
        if (!esAdmin) {
          query = query.eq("usuario_id", session.user.id);
        }

        const { data, error } = await query;
        if (!error && data) {
          setComercios(data);

          // Cargar los domicilios estructurados de esos comercios
          const ids = data.map((c) => c.id);
          if (ids.length > 0) {
            const { data: doms } = await supabase
              .from("domicilios")
              .select("*")
              .in("comercio_id", ids);

            if (doms) {
              const mapa = {};
              doms.forEach((d) => {
                mapa[d.comercio_id] = d;
              });
              setDomiciliosMap(mapa);
            }
          }
        }
      }
      setCargandoDatos(false);
    };
    cargarPerfiles();
  }, []);

  const manejarCambio = (e) => setFormulario({ ...formulario, [e.target.name]: e.target.value });

  const limpiarFormulario = () => {
    setEditandoId(null);
    setFormulario({ nombre: "", giro: "" });
    setUbicacion(UBICACION_VACIA);
    setResetKey((k) => k + 1);
  };

  const guardar = async (e) => {
    e.preventDefault();
    setCargando(true);
    setMensaje("");

    if (!formulario.nombre.trim()) {
      setMensaje("Error: El nombre del negocio es obligatorio.");
      setCargando(false);
      return;
    }

    if (
      !/^\d{5}$/.test(ubicacion.codigoPostal) ||
      !ubicacion.colonia.trim() ||
      !ubicacion.municipio.trim() ||
      !ubicacion.estado.trim() ||
      !ubicacion.calle.trim() ||
      !ubicacion.numeroExterior.trim()
    ) {
      setMensaje("Error: Completa todos los campos obligatorios del domicilio (C.P., colonia, municipio, estado, calle y número exterior).");
      setCargando(false);
      return;
    }

    if (typeof ubicacion.latitud !== "number" || typeof ubicacion.longitud !== "number") {
      setMensaje("Error: Haz clic en el mapa para confirmar la ubicación exacta del negocio.");
      setCargando(false);
      return;
    }

    const supabase = getSupabase();
    const { data: { session } } = await supabase.auth.getSession();
    const userIdActual = session?.user?.id;

    if (!userIdActual) {
      setMensaje("Error: No pudimos detectar tu sesión activa.");
      setCargando(false);
      return;
    }

    const direccionFormateada = `${ubicacion.calle.trim()} #${ubicacion.numeroExterior.trim()}${
      ubicacion.numeroInterior?.trim() ? ` Int. ${ubicacion.numeroInterior.trim()}` : ""
    }, Col. ${ubicacion.colonia.trim()}, C.P. ${ubicacion.codigoPostal}, ${ubicacion.municipio.trim()}, ${ubicacion.estado.trim()}`;

    const datosGuardar = {
      nombre: formulario.nombre.trim(),
      categoria: formulario.giro.trim(),
      direccion: direccionFormateada,
    };

    let comercioIdGuardado = editandoId;

    if (editandoId) {
      const { error } = await supabase.from("comercios").update(datosGuardar).eq("id", editandoId);
      if (error) {
        setMensaje(`Error al actualizar: ${error.message}`);
        setCargando(false);
        return;
      }
      setComercios(comercios.map((c) => (c.id === editandoId ? { ...c, ...datosGuardar } : c)));
    } else {
      const { data, error } = await supabase
        .from("comercios")
        .insert([{ ...datosGuardar, usuario_id: userIdActual }])
        .select()
        .single();

      if (error) {
        setMensaje(`Error de base de datos: ${error.message}`);
        setCargando(false);
        return;
      }
      comercioIdGuardado = data.id;
      setComercios([...comercios, data]);
    }

    // Guardar el domicilio validado con coordenadas en la tabla domicilios
    try {
      const resDom = await fetch("/api/domicilios", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({
          comercioId: comercioIdGuardado,
          ...ubicacion,
        }),
      });

      const dataDom = await resDom.json();
      if (!resDom.ok) {
        setMensaje(`Negocio guardado, pero hubo un error al guardar el pin del mapa: ${dataDom.error}`);
        setCargando(false);
        return;
      }

      if (dataDom.domicilio) {
        setDomiciliosMap((prev) => ({
          ...prev,
          [comercioIdGuardado]: dataDom.domicilio,
        }));
      }
    } catch {
      setMensaje("Negocio guardado, pero no se pudo conectar para guardar las coordenadas.");
      setCargando(false);
      return;
    }

    setMensaje(editandoId ? "¡Negocio y ubicación actualizados correctamente!" : "¡Negocio y ubicación registrados correctamente!");
    limpiarFormulario();
    setCargando(false);
  };

  const editar = (comercio) => {
    setEditandoId(comercio.id);
    setFormulario({
      nombre: comercio.nombre || "",
      giro: comercio.categoria || "",
    });

    const dom = domiciliosMap[comercio.id];
    if (dom) {
      setUbicacion({
        codigoPostal: dom.codigo_postal || "",
        asentamientoId: dom.asentamiento_id || null,
        colonia: dom.colonia || "",
        municipio: dom.municipio || "",
        estado: dom.estado || "",
        calle: dom.calle || "",
        numeroExterior: dom.numero_exterior || "",
        numeroInterior: dom.numero_interior || "",
        referencias: dom.referencias || "",
        latitud: dom.latitud ? Number(dom.latitud) : null,
        longitud: dom.longitud ? Number(dom.longitud) : null,
      });
    } else {
      setUbicacion(UBICACION_VACIA);
    }

    setResetKey((k) => k + 1);
    setMensaje("");
    window.scrollTo({ top: 0, behavior: "smooth" });
  };

  const borrar = async (id) => {
    if (!window.confirm("¿Estás seguro de eliminar este negocio?")) return;
    const supabase = getSupabase();
    const { error } = await supabase.from("comercios").delete().eq("id", id);
    if (!error) {
      setComercios(comercios.filter((c) => c.id !== id));
      setDomiciliosMap((prev) => {
        const copia = { ...prev };
        delete copia[id];
        return copia;
      });
    }
  };

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Mis Negocios</h1>
      <form onSubmit={guardar} className="bg-white rounded-xl shadow p-6 mb-8 max-w-3xl border-t-4 border-viex-blue">
        <h2 className="text-lg font-semibold mb-4 text-slate-800">
          {editandoId ? "Editar negocio y ubicación" : "Agregar nuevo negocio"}
        </h2>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-4 mb-6">
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nombre *</label>
            <input
              name="nombre"
              value={formulario.nombre}
              onChange={manejarCambio}
              placeholder="Ej. Café Central Torreón"
              className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm"
            />
          </div>
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Giro *</label>
            <input
              name="giro"
              value={formulario.giro}
              onChange={manejarCambio}
              placeholder="Ej. Cafetería, Restaurante, Hotel"
              className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm"
            />
          </div>
        </div>

        <div className="border-t pt-4 mb-6">
          <h3 className="text-md font-semibold text-slate-800 mb-3">Domicilio y ubicación exacta</h3>
          <SelectorUbicacion
            key={resetKey}
            valorInicial={ubicacion}
            onChange={setUbicacion}
          />
        </div>

        {mensaje && (
          <p className={`text-sm font-medium mb-4 p-3 rounded-lg ${mensaje.includes("Error") || mensaje.includes("error") ? "bg-red-100 text-red-700" : "bg-green-100 text-green-700"}`}>
            {mensaje}
          </p>
        )}

        <div className="flex gap-2">
          <button
            type="submit"
            disabled={cargando}
            className="bg-viex-blue text-white rounded-lg px-5 py-2.5 font-medium disabled:bg-gray-400"
          >
            {cargando ? "Guardando..." : editandoId ? "Guardar cambios" : "Registrar negocio"}
          </button>
          {editandoId && (
            <button
              type="button"
              onClick={limpiarFormulario}
              className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2.5 font-medium"
            >
              Cancelar
            </button>
          )}
        </div>
      </form>

      <h2 className="text-xl font-bold mb-4">Negocios registrados</h2>
      {cargandoDatos ? (
        <p className="text-slate-500">Cargando...</p>
      ) : comercios.length === 0 ? (
        <p className="text-slate-500 p-4 border rounded">No tienes negocios registrados aún.</p>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {comercios.map((comercio) => {
            const tienePin = Boolean(domiciliosMap[comercio.id]?.ubicacion_confirmada);
            return (
              <div key={comercio.id} className="bg-white rounded-xl shadow p-5 border-l-4 border-slate-800 flex flex-col justify-between">
                <div>
                  <div className="flex items-start justify-between gap-2">
                    <h3 className="text-lg font-bold text-slate-800">{comercio.nombre}</h3>
                    {tienePin ? (
                      <span className="bg-green-100 text-green-800 text-xs px-2 py-0.5 rounded-full font-medium shrink-0">
                        Ubicación verificada
                      </span>
                    ) : (
                      <span className="bg-amber-100 text-amber-800 text-xs px-2 py-0.5 rounded-full font-medium shrink-0">
                        Falta pin en mapa
                      </span>
                    )}
                  </div>
                  <span className="inline-block bg-blue-100 text-blue-800 text-xs px-2 py-1 rounded mt-1 mb-3 font-medium">
                    {comercio.categoria || "Sin giro"}
                  </span>
                  <p className="text-sm text-slate-600 mb-4">{comercio.direccion}</p>
                </div>
                <div className="flex gap-3 mt-auto pt-4 border-t">
                  <button onClick={() => editar(comercio)} className="text-sm font-medium text-viex-blue hover:underline">
                    Editar
                  </button>
                  <button onClick={() => borrar(comercio.id)} className="text-sm font-medium text-red-500 hover:underline">
                    Borrar
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </>
  );
}