"use client";
import { useState, useEffect, useCallback, useRef } from "react";
import { createBrowserClient } from "@supabase/ssr";
import LectorQrCanje from "../../../components/LectorQrCanje";
import {
  alternarEstadoAcertijoComercio,
  alternarEstadoCuponComercio,
  borrarCuponComercio,
  canjearCuponIndividual,
  cargarComerciosUsuarioCupones,
  cargarDatosCuponesComercio,
  crearAcertijoComercio,
  crearCoordinadorCanje,
  crearCuponComercio,
  validarTokenCanje,
} from "../../../lib/cupones-canje";

function getSupabase() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) return null;
  return createBrowserClient(url, key);
}

export default function Cupones() {
  const [userId, setUserId] = useState(null);
  const [comercios, setComercios] = useState([]);
  const [comercioId, setComercioId] = useState("");
  const [comerciosOmitidos, setComerciosOmitidos] = useState(0);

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
  const [mostrarLectorQr, setMostrarLectorQr] = useState(false);
  const [canjeando, setCanjeando] = useState(false);
  const [resultadoValidacion, setResultadoValidacion] = useState(null);

  const [cargando, setCargando] = useState(true);
  const [guardando, setGuardando] = useState(false);
  const [errorMsg, setErrorMsg] = useState("");

  const coordinadorCanjeRef = useRef(crearCoordinadorCanje());
  const comercioActual = comercios.find((c) => c.id === comercioId) || null;

  useEffect(() => {
    let cancelado = false;

    const inicializar = async () => {
      setCargando(true);
      setErrorMsg("");
      const supabase = getSupabase();
      if (!supabase) {
        setCargando(false);
        return;
      }

      const resultado = await cargarComerciosUsuarioCupones(supabase);
      if (cancelado) return;

      if (!resultado.ok) {
        if (resultado.error?.tipo !== "no_autenticado") {
          setErrorMsg(resultado.error?.mensaje || "No se pudieron consultar tus comercios.");
        }
        setUserId(null);
        setComercios([]);
        setComercioId("");
        setCargando(false);
        return;
      }

      setUserId(resultado.user.id);
      setComercios(resultado.comercios);
      setComerciosOmitidos(resultado.comerciosOmitidosPorConflicto || 0);

      if (resultado.comercios.length > 0) {
        setComercioId(resultado.comercios[0].id);
      } else {
        setCargando(false);
      }
    };

    inicializar();
    return () => {
      cancelado = true;
    };
  }, []);

  useEffect(() => {
    if (!comercioActual || !userId) return;

    let cancelado = false;

    const cargarDatosComercio = async () => {
      setCargando(true);
      setErrorMsg("");
      setAcertijoSeleccionadoId("");
      setResultadoValidacion(null);
      setMostrarLectorQr(false);

      const supabase = getSupabase();
      if (!supabase) {
        setCargando(false);
        return;
      }

      const resultado = await cargarDatosCuponesComercio(supabase, {
        comercio: comercioActual,
        userId,
      });

      if (cancelado) return;

      setCupones(resultado.cupones || []);
      setAcertijos(resultado.acertijos || []);
      setEstadisticas(resultado.estadisticas || {});

      if (!resultado.ok && resultado.error?.mensaje) {
        setErrorMsg(resultado.error.mensaje);
      }

      setCargando(false);
    };

    cargarDatosComercio();
    return () => {
      cancelado = true;
    };
  }, [comercioActual, userId]);

  const manejarCambioComercio = (nuevoComercioId) => {
    setComercioId(nuevoComercioId);
    setResultadoValidacion(null);
    setMostrarLectorQr(false);
    setErrorMsg("");
  };

  async function crearAcertijo(e) {
    e.preventDefault();
    if (!comercioActual || !userId || guardandoAcertijo) return;

    if (!preguntaAcertijo.trim() || !respuestaAcertijo.trim()) {
      setErrorMsg("Escribe tanto la pregunta como la respuesta correcta del acertijo.");
      return;
    }

    setGuardandoAcertijo(true);
    setErrorMsg("");
    const supabase = getSupabase();
    const resultado = await crearAcertijoComercio(supabase, {
      comercio: comercioActual,
      userId,
      pregunta: preguntaAcertijo,
      respuestaCorrecta: respuestaAcertijo,
    });

    if (!resultado.ok) {
      setErrorMsg(resultado.error.mensaje);
    } else if (resultado.acertijo) {
      setAcertijos((prev) => [resultado.acertijo, ...prev]);
      setPreguntaAcertijo("");
      setRespuestaAcertijo("");
      setAcertijoSeleccionadoId(resultado.acertijo.id);
    }
    setGuardandoAcertijo(false);
  }

  async function alternarAcertijo(id, estadoActual) {
    if (!comercioActual || !userId) return;
    setErrorMsg("");
    const supabase = getSupabase();
    const resultado = await alternarEstadoAcertijoComercio(supabase, {
      comercio: comercioActual,
      userId,
      acertijoId: id,
      estadoActual,
    });

    if (!resultado.ok) {
      setErrorMsg(resultado.error.mensaje);
      return;
    }

    const actualizado = resultado.acertijo;
    setAcertijos((prev) => prev.map((a) => (a.id === id ? actualizado : a)));
    if (!actualizado.activo && acertijoSeleccionadoId === id) {
      setAcertijoSeleccionadoId("");
    }
  }

  async function crear(e) {
    e.preventDefault();
    if (guardando) return;
    if (!titulo.trim() || !comercioActual || !userId) {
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
    const resultado = await crearCuponComercio(supabase, {
      comercio: comercioActual,
      userId,
      titulo,
      requiereAcertijo,
      acertijoId: acertijoSeleccionadoId,
    });

    if (!resultado.ok) {
      setErrorMsg(resultado.error.mensaje);
    } else if (resultado.cupon) {
      setCupones((prev) => [resultado.cupon, ...prev]);
      setEstadisticas((prev) => ({
        ...prev,
        [resultado.cupon.id]: { obtenidos: 0, canjeados: 0 },
      }));
      setTitulo("");
      setRequiereAcertijo(false);
      setAcertijoSeleccionadoId("");
    }
    setGuardando(false);
  }

  async function alternar(id, estadoActual) {
    if (!comercioActual || !userId) return;
    setErrorMsg("");
    const supabase = getSupabase();
    const resultado = await alternarEstadoCuponComercio(supabase, {
      comercio: comercioActual,
      userId,
      cuponId: id,
      estadoActual,
    });

    if (!resultado.ok) {
      setErrorMsg(resultado.error.mensaje);
      return;
    }

    setCupones((prev) => prev.map((c) => (c.id === id ? resultado.cupon : c)));
  }

  async function borrar(id) {
    if (!comercioActual || !userId) return;
    const confirmar = window.confirm(
      "¿Deseas eliminar este cupón? (Si ya fue obtenido por usuarios, te recomendamos desactivarlo en lugar de borrarlo)."
    );
    if (!confirmar) return;

    setErrorMsg("");
    const supabase = getSupabase();
    const resultado = await borrarCuponComercio(supabase, {
      comercio: comercioActual,
      userId,
      cuponId: id,
    });

    if (!resultado.ok) {
      setErrorMsg(resultado.error.mensaje);
      return;
    }

    setCupones((prev) => prev.filter((c) => c.id !== id));
  }

  const procesarCanje = useCallback(
    async (tokenEntrada) => {
      if (!comercioActual || !userId) {
        setResultadoValidacion({
          valido: false,
          texto: "Selecciona un comercio autorizado para realizar el canje.",
        });
        return;
      }

      return coordinadorCanjeRef.current.ejecutar(async () => {
        const validacion = validarTokenCanje(tokenEntrada);
        if (!validacion.valido) {
          setResultadoValidacion({
            valido: false,
            texto: validacion.mensaje,
          });
          return;
        }

        setCanjeando(true);
        setResultadoValidacion(null);

        try {
          const supabase = getSupabase();
          const resultado = await canjearCuponIndividual(supabase, {
            comercio: comercioActual,
            userId,
            tokenEntrada: validacion.token,
            recargarEstadisticas: true,
          });

          if (!resultado.ok) {
            setResultadoValidacion({
              valido: false,
              texto: resultado.error.mensaje,
            });
            return;
          }

          const avisoEstadisticas = resultado.estadisticasActualizadas
            ? ""
            : " (No se pudieron refrescar las estadísticas al instante).";

          setResultadoValidacion({
            valido: true,
            texto: `Cupón canjeado con éxito (ID de canje: ${resultado.canjeId}).${avisoEstadisticas}`,
          });
          setCodigoValidar("");

          if (resultado.estadisticasActualizadas && resultado.estadisticas) {
            setEstadisticas(resultado.estadisticas);
          }
        } finally {
          setCanjeando(false);
        }
      });
    },
    [comercioActual, userId]
  );

  async function validarQR(e) {
    e.preventDefault();
    await procesarCanje(codigoValidar);
  }

  const manejarQrDetectado = useCallback(
    async (valorDetectado) => {
      setCodigoValidar(valorDetectado);
      setMostrarLectorQr(false);
      await procesarCanje(valorDetectado);
    },
    [procesarCanje]
  );

  const acertijosActivos = acertijos.filter((a) => a.activo);
  const mapaAcertijos = Object.fromEntries(acertijos.map((a) => [a.id, a]));

  return (
    <>
      <div className="flex flex-col md:flex-row justify-between md:items-center gap-3 mb-6">
        <h1 className="text-2xl font-bold">Cupones y ofertas</h1>

        {comercios.length > 0 ? (
          <div className="flex items-center gap-2">
            <span className="text-xs font-medium text-slate-500">Comercio:</span>
            <select
              aria-label="Seleccionar comercio"
              value={comercioId}
              onChange={(e) => manejarCambioComercio(e.target.value)}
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

      {comerciosOmitidos > 0 && (
        <div className="bg-amber-50 border border-amber-200 text-amber-800 rounded-lg p-3 mb-6 text-xs">
          Se omitieron {comerciosOmitidos} comercio(s) con identificadores de propiedad contradictorios.
        </div>
      )}

      {/* Canje de QR individual del usuario */}
      <div className="bg-slate-50 border rounded-lg p-4 mb-6">
        <h2 className="text-sm font-semibold text-slate-700 mb-2">
          Canjear cupón individual del cliente (Token QR)
        </h2>
        <form onSubmit={validarQR} className="flex flex-col sm:flex-row gap-2">
          <input
            aria-label="Token UUID individual del cliente"
            className="border rounded p-2 flex-1 bg-white text-sm font-mono disabled:bg-slate-100"
            placeholder="Escanea o pega el token UUID del cliente..."
            value={codigoValidar}
            onChange={(e) => setCodigoValidar(e.target.value)}
            disabled={canjeando || !comercioActual}
          />
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => setMostrarLectorQr((prev) => !prev)}
              disabled={canjeando || !comercioActual}
              className="border border-slate-300 bg-white text-slate-700 text-sm rounded px-3 py-2 hover:bg-slate-100 disabled:bg-slate-100 disabled:text-slate-400"
            >
              {mostrarLectorQr ? "Cerrar cámara" : "Escanear QR"}
            </button>
            <button
              type="submit"
              disabled={canjeando || !comercioActual}
              className="bg-slate-800 text-white text-sm rounded px-4 py-2 hover:bg-slate-700 disabled:bg-gray-400"
            >
              {canjeando ? "Canjeando..." : "Confirmar canje"}
            </button>
          </div>
        </form>

        <LectorQrCanje
          activo={mostrarLectorQr}
          deshabilitado={canjeando || !comercioActual}
          onDetectarCodigo={manejarQrDetectado}
          onCerrar={() => setMostrarLectorQr(false)}
        />

        {resultadoValidacion && (
          <p
            role={resultadoValidacion.valido ? "status" : "alert"}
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
                  disabled={guardandoAcertijo || !comercioActual}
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
                        Respuesta:{" "}
                        <span className="font-semibold text-slate-700">
                          {a.respuesta_correcta}
                        </span>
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
            disabled={guardando || !comercioActual}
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
        <p className="text-slate-500 bg-slate-50 p-4 rounded border">
          No hay cupones registrados aún.
        </p>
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
                      <span className="text-xs bg-slate-50 text-slate-600 border border-slate-200 font-medium px-2.5 py-1 rounded">
                        Obtenidos: {stats.obtenidos}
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
