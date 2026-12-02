"use client";
import { useState, useEffect, useCallback } from "react";
import { createBrowserClient } from "@supabase/ssr";

const ERRORES_CANJE = {
  NO_AUTENTICADO: "Inicia sesión para continuar.",
  CUPON_NO_DISPONIBLE: "Esta promoción ya no está disponible o expiró.",
  CUPON_AGOTADO: "Se alcanzó el límite global de canjes.",
  TOKEN_INVALIDO: "El código QR no corresponde a un cupón obtenido.",
  CANJE_NO_AUTORIZADO: "Este cupón pertenece a otro comercio o no tienes permiso.",
  CUPON_YA_CANJEADO: "Este cupón ya fue utilizado anteriormente.",
};

export default function Cupones() {
  const [comercios, setComercios] = useState([]);
  const [comercioId, setComercioId] = useState("");
  const [esAdmin, setEsAdmin] = useState(false);

  const [cupones, setCupones] = useState([]);
  const [acertijos, setAcertijos] = useState([]);
  const [estadisticas, setEstadisticas] = useState({});

  // Formulario nuevo cupón
  const [titulo, setTitulo] = useState("");
  const [requiereAcertijo, setRequiereAcertijo] = useState(false);
  const [acertijoSeleccionadoId, setAcertijoSeleccionadoId] = useState("");

  // Formulario nuevo acertijo
  const [mostrarAcertijos, setMostrarAcertijos] = useState(false);
  const [preguntaAcertijo, setPreguntaAcertijo] = useState("");
  const [respuestaAcertijo, setRespuestaAcertijo] = useState("");
  const [guardandoAcertijo, setGuardandoAcertijo] = useState(false);

  // Canje QR individual
  const [codigoValidar, setCodigoValidar] = useState("");
  const [canjeando, setCanjeando] = useState(false);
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

  const cargarEstadisticas = useCallback(async (idComercio) => {
    const supabase = getSupabase();
    if (!supabase || !idComercio) return;

    const { data, error } = await supabase.rpc("estadisticas_cupones_comercio", {
      p_comercio_id: idComercio,
    });

    if (!error && data) {
      const mapa = {};
      data.forEach((row) => {
        mapa[row.cupon_id] = {
          obtenidos: Number(row.total_obtenidos || 0),
          canjeados: Number(row.total_canjeados || 0),
        };
      });
      setEstadisticas(mapa);
    }
  }, []);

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

    const cargarDatosComercio = async () => {
      setCargando(true);
      setErrorMsg("");
      setAcertijoSeleccionadoId("");
      const supabase = getSupabase();
      if (!supabase) return;

      const [
        { data: misCupones, error: errCupones },
        { data: misAcertijos, error: errAcertijos },
      ] = await Promise.all([
        supabase
          .from("cupones")
          .select("*")
          .eq("comercio_id", comercioId)
          .order("created_at", { ascending: false }),
        supabase
          .from("acertijos")
          .select("*")
          .eq("comercio_id", comercioId)
          .order("created_at", { ascending: false }),
      ]);

      if (errCupones) setErrorMsg(`Error cargando cupones: ${errCupones.message}`);
      else setCupones(misCupones || []);

      if (errAcertijos) setErrorMsg(`Error cargando acertijos: ${errAcertijos.message}`);
      else setAcertijos(misAcertijos || []);

      await cargarEstadisticas(comercioId);
      setCargando(false);
    };

    cargarDatosComercio();
  }, [comercioId, cargarEstadisticas]);

  async function crearAcertijo(e) {
    e.preventDefault();
    if (!preguntaAcertijo.trim() || !respuestaAcertijo.trim() || !comercioId) {
      setErrorMsg("Escribe tanto la pregunta como la respuesta correcta del acertijo.");
      return;
    }

    setGuardandoAcertijo(true);
    setErrorMsg("");
    const supabase = getSupabase();

    const { data, error } = await supabase
      .from("acertijos")
      .insert([
        {
          comercio_id: comercioId,
          pregunta: preguntaAcertijo.trim(),
          respuesta_correcta: respuestaAcertijo.trim(),
          activo: true,
        },
      ])
      .select()
      .single();

    if (error) {
      setErrorMsg(`Error al crear acertijo: ${error.message}`);
    } else if (data) {
      setAcertijos([data, ...acertijos]);
      setPreguntaAcertijo("");
      setRespuestaAcertijo("");
      setAcertijoSeleccionadoId(data.id);
    }
    setGuardandoAcertijo(false);
  }

  async function alternarAcertijo(id, estadoActual) {
    const supabase = getSupabase();
    const nuevoEstado = !estadoActual;
    const { error } = await supabase
      .from("acertijos")
      .update({ activo: nuevoEstado })
      .eq("id", id);

    if (!error) {
      setAcertijos(acertijos.map((a) => (a.id === id ? { ...a, activo: nuevoEstado } : a)));
      if (!nuevoEstado && acertijoSeleccionadoId === id) {
        setAcertijoSeleccionadoId("");
      }
    } else {
      setErrorMsg(`Error al actualizar acertijo: ${error.message}`);
    }
  }

  async function crear(e) {
    e.preventDefault();
    if (!titulo.trim() || !comercioId) {
      setErrorMsg("Por favor, ingresa el título del cupón y selecciona un comercio.");
      return;
    }

    if (requiereAcertijo && !acertijoSeleccionadoId) {
      setErrorMsg("Selecciona un acertijo activo o desmarca la opción de acertijo.");
      return;
    }

    setGuardando(true);
    setErrorMsg("");

    const supabase = getSupabase();
    const { data: { session } } = await supabase.auth.getSession();
    const userIdActual = session?.user?.id;

    if (!userIdActual) {
      setErrorMsg("Error: No pudimos detectar tu sesión activa.");
      setGuardando(false);
      return;
    }

    const nuevoCupon = {
      comercio_id: comercioId,
      usuario_id: userIdActual,
      titulo: titulo.trim(),
      codigo_qr: `VIEX-${Date.now().toString().slice(-6)}-${Math.floor(Math.random() * 1000)}`,
      acertijo_id: requiereAcertijo ? acertijoSeleccionadoId : null,
      activo: true,
    };

    const { data, error } = await supabase
      .from("cupones")
      .insert([nuevoCupon])
      .select()
      .single();

    if (error) {
      setErrorMsg(`Error de base de datos: ${error.message}`);
    } else if (data) {
      setCupones([data, ...cupones]);
      setEstadisticas((prev) => ({
        ...prev,
        [data.id]: { obtenidos: 0, canjeados: 0 },
      }));
      setTitulo("");
      setRequiereAcertijo(false);
      setAcertijoSeleccionadoId("");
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
    const confirmar = window.confirm(
      "¿Deseas eliminar este cupón? (Si ya fue obtenido por usuarios, te recomendamos desactivarlo en lugar de borrarlo)."
    );
    if (!confirmar) return;
    const supabase = getSupabase();
    const { error } = await supabase.from("cupones").delete().eq("id", id);
    if (!error) {
      setCupones(cupones.filter((c) => c.id !== id));
    } else {
      setErrorMsg(
        `No se puede borrar (probablemente ya fue obtenido por usuarios; usa el botón Activo/Inactivo para desactivarlo): ${error.message}`
      );
    }
  }

  async function validarQR(e) {
    e.preventDefault();
    const limpio = codigoValidar.trim();
    if (!limpio || !comercioId) return;

    const esUUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(limpio);
    if (!esUUID) {
      setResultadoValidacion({
        valido: false,
        texto: "Formato inválido. Escanea o pega el token UUID individual del cupón obtenido por el cliente.",
      });
      return;
    }

    setCanjeando(true);
    setResultadoValidacion(null);
    const supabase = getSupabase();

    const { data: canjeId, error } = await supabase.rpc("canjear_cupon", {
      p_token_canje: limpio,
      p_comercio_id: comercioId,
    });

    if (error) {
      const mensajeLegible =
        ERRORES_CANJE[error.message] || `No se pudo canjear: ${error.message}`;
      setResultadoValidacion({ valido: false, texto: mensajeLegible });
    } else {
      setResultadoValidacion({
        valido: true,
        texto: `Cupón canjeado con éxito (ID de canje: ${canjeId}).`,
      });
      setCodigoValidar("");
      // Refresca el contador de canjes al instante
      await cargarEstadisticas(comercioId);
    }
    setCanjeando(false);
  }

  const acertijosActivos = acertijos.filter((a) => a.activo);
  const mapaAcertijos = Object.fromEntries(acertijos.map((a) => [a.id, a]));

  return (
    <>
      <div className="flex flex-col md:flex-row justify-between md:items-center gap-3 mb-6">
        <h1 className="text-2xl font-bold">Cupones y ofertas</h1>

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

      {/* Canje de QR individual del usuario */}
      <div className="bg-slate-50 border rounded-lg p-4 mb-6">
        <h2 className="text-sm font-semibold text-slate-700 mb-2">
          Canjear cupón individual del cliente (Token QR)
        </h2>
        <form onSubmit={validarQR} className="flex gap-2">
          <input
            className="border rounded p-2 flex-1 bg-white text-sm font-mono"
            placeholder="Escanea o pega el token UUID del cliente..."
            value={codigoValidar}
            onChange={(e) => setCodigoValidar(e.target.value)}
          />
          <button
            type="submit"
            disabled={canjeando || !comercioId}
            className="bg-slate-800 text-white text-sm rounded px-4 py-2 hover:bg-slate-700 disabled:bg-gray-400"
          >
            {canjeando ? "Canjeando..." : "Confirmar canje"}
          </button>
        </form>
        {resultadoValidacion && (
          <p
            className={`text-sm font-medium mt-2 ${
              resultadoValidacion.valido ? "text-green-600" : "text-red-500"
            }`}
          >
            {resultadoValidacion.texto}
          </p>
        )}
      </div>

      {/* Catálogo de Acertijos del Comercio */}
      <div className="bg-white border rounded-lg p-4 mb-6 shadow-sm">
        <div className="flex justify-between items-center">
          <div>
            <h2 className="text-base font-bold text-slate-800">
              Catálogo de acertijos ({acertijosActivos.length} activos)
            </h2>
            <p className="text-xs text-slate-500">
              Crea preguntas para que los usuarios las resuelvan antes de obtener tus cupones.
            </p>
          </div>
          <button
            type="button"
            onClick={() => setMostrarAcertijos(!mostrarAcertijos)}
            className="text-xs font-semibold bg-viex-dark text-white px-3 py-1.5 rounded hover:opacity-90"
          >
            {mostrarAcertijos ? "Ocultar acertijos" : "Gestionar acertijos"}
          </button>
        </div>

        {mostrarAcertijos && (
          <div className="mt-4 pt-4 border-t space-y-4">
            <form onSubmit={crearAcertijo} className="grid grid-cols-1 md:grid-cols-3 gap-2">
              <input
                className="border rounded p-2 text-sm md:col-span-2"
                placeholder="Pregunta (ej. ¿Qué tiene agujas y no cose?)"
                value={preguntaAcertijo}
                onChange={(e) => setPreguntaAcertijo(e.target.value)}
              />
              <div className="flex gap-2">
                <input
                  className="border rounded p-2 text-sm flex-1"
                  placeholder="Respuesta (ej. Reloj)"
                  value={respuestaAcertijo}
                  onChange={(e) => setRespuestaAcertijo(e.target.value)}
                />
                <button
                  type="submit"
                  disabled={guardandoAcertijo || !comercioId}
                  className="bg-viex-blue text-white rounded px-4 text-sm font-medium disabled:bg-gray-400"
                >
                  {guardandoAcertijo ? "..." : "Agregar"}
                </button>
              </div>
            </form>

            {acertijos.length === 0 ? (
              <p className="text-xs text-slate-500">
                Este comercio aún no tiene acertijos registrados.
              </p>
            ) : (
              <ul className="divide-y border rounded bg-slate-50">
                {acertijos.map((a) => (
                  <li
                    key={a.id}
                    className="p-3 flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-sm"
                  >
                    <div>
                      <p className="font-medium text-slate-800">{a.pregunta}</p>
                      <p className="text-xs text-slate-500">
                        Respuesta: <span className="font-semibold text-slate-700">{a.respuesta_correcta}</span>
                      </p>
                    </div>
                    <button
                      type="button"
                      onClick={() => alternarAcertijo(a.id, a.activo)}
                      className={`px-2.5 py-1 text-xs font-medium rounded self-start sm:self-center ${
                        a.activo
                          ? "bg-green-100 text-green-700 hover:bg-green-200"
                          : "bg-slate-200 text-slate-600 hover:bg-slate-300"
                      }`}
                    >
                      {a.activo ? "Activo" : "Inactivo"}
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </div>
        )}
      </div>

      {/* Formulario de creación de cupón con acertijo opcional */}
      <form onSubmit={crear} className="bg-white border rounded-lg p-4 mb-6 shadow-sm space-y-3">
        <div className="flex flex-col sm:flex-row gap-2">
          <input
            className="border rounded p-2 flex-1"
            placeholder="Nuevo cupón (ej. 20% en postres)"
            value={titulo}
            onChange={(e) => setTitulo(e.target.value)}
          />
          <button
            type="submit"
            disabled={guardando || !comercioId}
            className="bg-viex-blue text-white rounded px-6 py-2 font-medium disabled:bg-gray-400"
          >
            {guardando ? "Creando..." : "Crear cupón"}
          </button>
        </div>

        <div className="flex flex-col sm:flex-row sm:items-center gap-3 pt-1">
          <label className="inline-flex items-center gap-2 text-sm text-slate-700 cursor-pointer">
            <input
              type="checkbox"
              checked={requiereAcertijo}
              onChange={(e) => {
                setRequiereAcertijo(e.target.checked);
                if (!e.target.checked) setAcertijoSeleccionadoId("");
              }}
              className="rounded border-slate-300"
            />
            <span>¿Requiere resolver un acertijo para obtenerlo?</span>
          </label>

          {requiereAcertijo && (
            <div className="flex-1 flex items-center gap-2">
              {acertijosActivos.length > 0 ? (
                <select
                  value={acertijoSeleccionadoId}
                  onChange={(e) => setAcertijoSeleccionadoId(e.target.value)}
                  className="border rounded p-1.5 text-sm flex-1 bg-slate-50"
                >
                  <option value="">-- Selecciona un acertijo activo --</option>
                  {acertijosActivos.map((a) => (
                    <option key={a.id} value={a.id}>
                      {a.pregunta}
                    </option>
                  ))}
                </select>
              ) : (
                <button
                  type="button"
                  onClick={() => setMostrarAcertijos(true)}
                  className="text-xs text-viex-blue underline font-medium"
                >
                  No tienes acertijos activos. Haz clic aquí para crear uno.
                </button>
              )}
            </div>
          )}
        </div>
      </form>

      {errorMsg && (
        <div className="bg-red-100 border-l-4 border-red-500 text-red-700 p-3 rounded mb-6 text-sm font-medium">
          {errorMsg}
        </div>
      )}

      {cargando ? (
        <p className="text-slate-500">Cargando cupones...</p>
      ) : cupones.length === 0 ? (
        <p className="text-slate-500 bg-slate-50 p-4 rounded border">No hay cupones registrados aún.</p>
      ) : (
        <ul className="space-y-3 mt-4">
          {cupones.map((c) => {
            const acertijoAsociado = c.acertijo_id ? mapaAcertijos[c.acertijo_id] : null;
            const stats = estadisticas[c.id] || { obtenidos: 0, canjeados: 0 };

            return (
              <li
                key={c.id}
                className="bg-white rounded shadow p-4 flex flex-col md:flex-row justify-between md:items-center gap-4 border-l-4 border-viex-blue"
              >
                <div className="flex items-center gap-4">
                  {c.codigo_qr && (
                    <img
                      src={`https://api.qrserver.com/v1/create-qr-code/?size=72x72&data=${encodeURIComponent(c.codigo_qr)}`}
                      alt="QR"
                      className="w-16 h-16 border rounded p-1 bg-white shadow-sm"
                    />
                  )}
                  <div>
                    <p className="font-bold text-slate-800 text-lg">{c.titulo}</p>
                    <div className="flex flex-wrap items-center gap-2 mt-1">
                      <span className="text-xs text-slate-500 font-mono bg-slate-100 px-2 py-1 rounded">
                        Código: {c.codigo_qr}
                      </span>
                      {acertijoAsociado ? (
                        <span className="text-xs bg-amber-100 text-amber-800 font-medium px-2 py-1 rounded">
                          Acertijo: {acertijoAsociado.pregunta}
                        </span>
                      ) : (
                        <span className="text-xs bg-slate-100 text-slate-600 px-2 py-1 rounded">
                          Obtención directa
                        </span>
                      )}
                      <span className="text-xs bg-blue-50 text-blue-700 border border-blue-200 font-semibold px-2.5 py-1 rounded">
                        Canjeado: {stats.canjeados} {stats.canjeados === 1 ? "vez" : "veces"}
                      </span>
                    </div>
                  </div>
                </div>

                <div className="flex gap-4 items-center">
                  <button
                    onClick={() => alternar(c.id, c.activo)}
                    className={`px-3 py-1 text-sm font-medium rounded ${
                      c.activo
                        ? "bg-green-100 text-green-700 hover:bg-green-200"
                        : "bg-slate-200 text-slate-600 hover:bg-slate-300"
                    }`}
                  >
                    {c.activo ? "Activo" : "Inactivo"}
                  </button>
                  <button
                    onClick={() => borrar(c.id)}
                    className="text-red-500 hover:text-red-700 font-medium text-sm underline"
                  >
                    Borrar
                  </button>
                </div>
              </li>
            );
          })}
        </ul>
      )}
    </>
  );
}