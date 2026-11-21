"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function Cupones() {
  const [cupones, setCupones] = useState([]);
  const [comercioId, setComercioId] = useState(null);
  const [infoSesion, setInfoSesion] = useState("Verificando sesión...");
  const [titulo, setTitulo] = useState("");
  const [codigoValidar, setCodigoValidar] = useState("");
  const [resultadoValidacion, setResultadoValidacion] = useState(null);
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
        setInfoSesion("Sin sesión activa.");
        setCargando(false);
        return;
      }

      const esAdmin = user.email === "viexcomercio@gmail.com";

      let queryComercios = supabase.from("comercios").select("*");
      if (!esAdmin) queryComercios = queryComercios.eq("usuario_id", user.id);
      const { data: misComercios } = await queryComercios;
      
      if (misComercios && misComercios.length > 0) {
        setComercioId(misComercios[0].id);
        setInfoSesion(esAdmin ? "Modo Administrador (VIEX)" : `Comercio: ${misComercios[0].nombre}`);

        let queryCupones = supabase.from("cupones").select("*").order("created_at", { ascending: false });
        if (!esAdmin) {
          const comercioIds = misComercios.map(c => c.id);
          queryCupones = queryCupones.in("comercio_id", comercioIds);
        }

        const { data: misCupones, error } = await queryCupones;
        if (!error) setCupones(misCupones || []);
      } else {
        setInfoSesion("Registra un negocio en tu Perfil primero.");
      }
      setCargando(false);
    };

    inicializar();
  }, []);

  async function crear(e) {
    e.preventDefault();
    if (!titulo.trim() || !comercioId) return;
    setGuardando(true);
    const supabase = getSupabase();

    const nuevoCupon = {
      comercio_id: comercioId,
      titulo: titulo.trim(),
      codigo_qr: `VIEX-${Date.now().toString().slice(-6)}-${Math.floor(Math.random() * 1000)}`,
      activo: true,
    };

    const { data, error } = await supabase.from("cupones").insert([nuevoCupon]).select().single();
    if (error) setErrorMsg(error.message);
    else if (data) {
      setCupones([data, ...cupones]);
      setTitulo("");
    }
    setGuardando(false);
  }

  async function alternar(id, estadoActual) {
    const supabase = getSupabase();
    const nuevoEstado = !estadoActual;
    const { error } = await supabase.from("cupones").update({ activo: nuevoEstado }).eq("id", id);
    if (!error) {
      setCupones(cupones.map((c) => (c.id === id ? { ...c, activo: nuevoEstado } : c)));
    }
  }

  async function borrar(id) {
    const confirmar = window.confirm("¿Estás seguro de que deseas eliminar este cupón?");
    if (!confirmar) return;
    const supabase = getSupabase();
    const { error } = await supabase.from("cupones").delete().eq("id", id);
    if (!error) {
      setCupones(cupones.filter((c) => c.id !== id));
    }
  }

  function validarQR(e) {
    e.preventDefault();
    const limpio = codigoValidar.trim();
    if (!limpio) return;

    const encontrado = cupones.find(
      (c) => c.codigo_qr?.toLowerCase() === limpio.toLowerCase()
    );

    if (!encontrado) {
      setResultadoValidacion({ valido: false, texto: "Código QR no encontrado." });
    } else if (!encontrado.activo) {
      setResultadoValidacion({ valido: false, texto: `El cupón "${encontrado.titulo}" está INACTIVO.` });
    } else {
      setResultadoValidacion({ valido: true, texto: `Válido: "${encontrado.titulo}".` });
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

      <div className="bg-slate-50 border rounded-lg p-4 mb-6">
        <h2 className="text-sm font-semibold text-slate-700 mb-2">Validar / Canjear cupón QR</h2>
        <form onSubmit={validarQR} className="flex gap-2">
          <input
            className="border rounded p-2 flex-1 bg-white text-sm"
            placeholder="Ingresa el código (ej. VIEX-...)"
            value={codigoValidar}
            onChange={(e) => setCodigoValidar(e.target.value)}
          />
          <button type="submit" className="bg-slate-800 text-white text-sm rounded px-4 py-2">
            Validar QR
          </button>
        </form>
        {resultadoValidacion && (
          <p className={`text-sm font-medium mt-2 ${resultadoValidacion.valido ? "text-green-600" : "text-red-500"}`}>
            {resultadoValidacion.texto}
          </p>
        )}
      </div>

      <form onSubmit={crear} className="flex gap-2 mb-6">
        <input
          className="border rounded p-2 flex-1"
          placeholder="Nuevo cupón (ej. 20% en postres)"
          value={titulo}
          onChange={(e) => setTitulo(e.target.value)}
        />
        <button type="submit" disabled={guardando} className="bg-viex-blue text-white rounded px-4 disabled:bg-gray-400">
          {guardando ? "Creando..." : "Crear"}
        </button>
      </form>

      {errorMsg && <p className="text-sm font-medium text-red-500 mb-4">{errorMsg}</p>}

      {cargando ? (
        <p className="text-slate-500">Cargando cupones...</p>
      ) : cupones.length === 0 ? (
        <p className="text-slate-500">No hay cupones registrados aún.</p>
      ) : (
        <ul className="space-y-3">
          {cupones.map((c) => (
            <li key={c.id} className="bg-white rounded shadow p-4 flex justify-between items-center gap-4">
              <div className="flex items-center gap-4">
                {c.codigo_qr && (
                  <img
                    src={`https://api.qrserver.com/v1/create-qr-code/?size=72x72&data=${encodeURIComponent(c.codigo_qr)}`}
                    alt="QR"
                    className="w-16 h-16 border rounded p-1 bg-white"
                  />
                )}
                <div>
                  <p className="font-semibold text-slate-800">{c.titulo}</p>
                  <p className="text-xs text-slate-500 font-mono mt-1">Código: {c.codigo_qr}</p>
                </div>
              </div>

              <div className="flex gap-4">
                <button
                  onClick={() => alternar(c.id, c.activo)}
                  className={c.activo ? "text-green-600 font-medium" : "text-slate-400 font-medium"}
                >
                  {c.activo ? "Activo" : "Inactivo"}
                </button>
                <button onClick={() => borrar(c.id)} className="text-red-500 hover:text-red-700 font-medium">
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