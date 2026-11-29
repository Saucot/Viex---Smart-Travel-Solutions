"use client";
import { useState, useEffect, useCallback, useRef } from "react";
import { createBrowserClient } from "@supabase/ssr";
import { loadStripe } from "@stripe/stripe-js";
import { Elements, CardElement, useStripe, useElements } from "@stripe/react-stripe-js";
import EstadoPago from "./EstadoPago";
import { leerParametrosPago } from "../../../lib/pagos-params";
import {
  detectarConfirmacionBackend,
  evaluarEstadoAfiliacion,
  evaluarPropiedadComercio,
  formatearFechaCorta,
  formatearFechaVigencia,
} from "../../../lib/afiliacion-estado";

const stripePromise = process.env.NEXT_PUBLIC_STRIPE_PUBLISHABLE_KEY
  ? loadStripe(process.env.NEXT_PUBLIC_STRIPE_PUBLISHABLE_KEY)
  : null;

const MAX_INTENTOS_CONFIRMACION = 12;
const INTERVALO_POLLING_MS = 2500;

function obtenerClienteSupabase() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) return null;
  return createBrowserClient(url, key);
}

function claseInsigniaAfiliacion(codigo) {
  if (codigo === "vigente") return "bg-green-100 text-green-700";
  if (codigo === "vencida") return "bg-red-100 text-red-700";
  return "bg-amber-100 text-amber-700";
}

function FormularioTarjetaEmbebido({
  miComercio,
  tarifaMensual,
  bloqueadoPorConfirmacion,
  onPagoEnviadoAStripe,
}) {
  const stripe = useStripe();
  const elements = useElements();
  const [titular, setTitular] = useState("");
  const [procesando, setProcesando] = useState(false);
  const [errorCard, setErrorCard] = useState("");

  const pagosHabilitados = Boolean(
    tarifaMensual?.habilitado &&
      tarifaMensual?.configurada &&
      typeof tarifaMensual?.montoMxn === "number"
  );

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!stripe || !elements || !pagosHabilitados || bloqueadoPorConfirmacion) return;

    setProcesando(true);
    setErrorCard("");

    try {
      const supabase = obtenerClienteSupabase();
      if (!supabase) {
        setErrorCard("No se pudo inicializar la sesión con Supabase.");
        setProcesando(false);
        return;
      }

      const {
        data: { session },
      } = await supabase.auth.getSession();

      if (!session?.access_token) {
        setErrorCard("Tu sesión expiró. Vuelve a iniciar sesión.");
        setProcesando(false);
        return;
      }

      const res = await fetch("/api/create-payment-intent", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({
          comercioId: miComercio?.id,
        }),
      });

      const data = await res.json();
      if (!res.ok || !data.clientSecret) {
        setErrorCard(data.error || "No se pudo preparar el cobro de afiliación.");
        setProcesando(false);
        return;
      }

      const cardElement = elements.getElement(CardElement);
      const { error, paymentIntent } = await stripe.confirmCardPayment(data.clientSecret, {
        payment_method: {
          card: cardElement,
          billing_details: { name: titular || miComercio?.nombre || "Comercio VIEX" },
        },
      });

      if (error) {
        setErrorCard(error.message || "La tarjeta fue rechazada.");
      } else if (paymentIntent?.status === "succeeded") {
        cardElement.clear();
        setTitular("");
        onPagoEnviadoAStripe({
          paymentIntentId: paymentIntent.id || data.paymentIntentId || null,
          comercioSnapshot: miComercio,
        });
      } else {
        setErrorCard(
          "El pago aún no fue confirmado por Stripe. Revisa el estado antes de intentar de nuevo."
        );
      }
    } catch {
      setErrorCard("Error de conexión al procesar la tarjeta.");
    }

    setProcesando(false);
  };

  if (!pagosHabilitados) {
    return (
      <div className="p-3 rounded-lg bg-amber-50 text-amber-800 text-sm border border-amber-200">
        {!tarifaMensual?.configurada
          ? "La tarifa mensual de afiliación aún no está configurada en el servidor."
          : "El flujo de pagos de afiliación aún no está habilitado en el servidor."}
      </div>
    );
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-4">
      <div>
        <label className="block text-xs font-semibold text-slate-600 uppercase mb-1">
          Nombre del titular de la tarjeta
        </label>
        <input
          type="text"
          required
          placeholder="Como aparece en la tarjeta"
          value={titular}
          onChange={(e) => setTitular(e.target.value)}
          disabled={procesando || bloqueadoPorConfirmacion}
          className="w-full border border-slate-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:border-indigo-500"
        />
      </div>

      <div>
        <label className="block text-xs font-semibold text-slate-600 uppercase mb-1">
          Datos de la tarjeta (Número, Fecha y CVC)
        </label>
        <div className="border border-slate-300 rounded-lg p-3 bg-white">
          <CardElement
            options={{
              style: {
                base: {
                  fontSize: "15px",
                  color: "#1e293b",
                  "::placeholder": { color: "#94a3b8" },
                },
                invalid: { color: "#dc2626" },
              },
            }}
          />
        </div>
      </div>

      {errorCard && (
        <div className="p-3 rounded-lg bg-red-50 text-red-700 text-sm font-medium border border-red-200">
          {errorCard}
        </div>
      )}

      <button
        type="submit"
        disabled={!stripe || procesando || bloqueadoPorConfirmacion}
        className="w-full bg-indigo-600 hover:bg-indigo-700 text-white font-semibold py-3 rounded-lg transition disabled:bg-slate-400"
      >
        {procesando
          ? "Procesando tarjeta..."
          : bloqueadoPorConfirmacion
          ? "Confirmación pendiente..."
          : `Pagar $${tarifaMensual.montoMxn.toLocaleString("es-MX")} MXN`}
      </button>
    </form>
  );
}

export default function PagosClient({ searchParams, tarifaMensual }) {
  const [comercios, setComercios] = useState([]);
  const [comercioSeleccionadoId, setComercioSeleccionadoId] = useState("");
  const [historial, setHistorial] = useState([]);
  const [esAdmin, setEsAdmin] = useState(false);
  const [cargando, setCargando] = useState(true);
  const [actualizando, setActualizando] = useState(false);
  const [errorCarga, setErrorCarga] = useState("");

  // Estado real de espera tras pago recibido por Stripe (sin acreditar localmente)
  const [confirmacionPendiente, setConfirmacionPendiente] = useState(null);
  const [mensajeConfirmado, setMensajeConfirmado] = useState("");
  const [avisoDemora, setAvisoDemora] = useState("");

  const usuarioIdRef = useRef(null);
  const paramsUrl = leerParametrosPago(searchParams);

  const cargarHistorialComercio = useCallback(async (supabase, comercioId) => {
    if (!supabase || !comercioId) return [];
    const { data, error } = await supabase
      .from("historial_pagos")
      .select("id, comercio_id, monto, estado, fecha, periodo_inicio, periodo_fin, stripe_session_id")
      .eq("comercio_id", comercioId)
      .order("fecha", { ascending: false });

    if (error) return [];
    return data || [];
  }, []);

  const recargarEstadoComercio = useCallback(
    async (comercioIdObjetivo) => {
      const supabase = obtenerClienteSupabase();
      const userId = usuarioIdRef.current;
      if (!supabase || !userId || !comercioIdObjetivo) {
        return { comercio: null, historial: [] };
      }

      const { data: comercioActual, error: errComercio } = await supabase
        .from("comercios")
        .select(
          "id, nombre, categoria, activo, usuario_id, auth_id, afiliacion_inicio_at, afiliacion_vigente_hasta, ultimo_pago"
        )
        .eq("id", comercioIdObjetivo)
        .maybeSingle();

      if (errComercio || !comercioActual) {
        return { comercio: null, historial: [] };
      }

      if (!evaluarPropiedadComercio(comercioActual, userId).autorizado) {
        return { comercio: null, historial: [] };
      }

      const histActual = await cargarHistorialComercio(supabase, comercioActual.id);

      setComercios((prev) =>
        prev.map((c) => (c.id === comercioActual.id ? comercioActual : c))
      );
      setHistorial(histActual);

      return { comercio: comercioActual, historial: histActual };
    },
    [cargarHistorialComercio]
  );

  useEffect(() => {
    const cargarDatos = async () => {
      const supabase = obtenerClienteSupabase();
      if (!supabase) {
        setCargando(false);
        return;
      }

      const {
        data: { session },
      } = await supabase.auth.getSession();
      const user = session?.user;

      if (!user) {
        setCargando(false);
        return;
      }

      usuarioIdRef.current = user.id;
      const admin = user.email === "viexcomercio@gmail.com";
      setEsAdmin(admin);

      if (admin) {
        const { data, error } = await supabase
          .from("comercios")
          .select(
            "id, nombre, categoria, activo, afiliacion_inicio_at, afiliacion_vigente_hasta, ultimo_pago"
          )
          .order("nombre", { ascending: true });

        if (error) {
          setErrorCarga("No se pudo cargar el listado de comercios.");
        } else if (data) {
          setComercios(data);
        }

        const { data: histData } = await supabase
          .from("historial_pagos")
          .select(
            "id, monto, estado, fecha, periodo_inicio, periodo_fin, stripe_session_id, comercios(nombre)"
          )
          .order("fecha", { ascending: false });

        if (histData) setHistorial(histData);
      } else {
        const { data, error } = await supabase
          .from("comercios")
          .select(
            "id, nombre, categoria, activo, usuario_id, auth_id, afiliacion_inicio_at, afiliacion_vigente_hasta, ultimo_pago"
          )
          .or(`usuario_id.eq.${user.id},auth_id.eq.${user.id}`)
          .order("nombre", { ascending: true });

        if (error) {
          setErrorCarga("No se pudo consultar la información de tu comercio.");
        } else if (data) {
          const propios = data.filter((c) => evaluarPropiedadComercio(c, user.id).autorizado);
          setComercios(propios);
          if (propios.length > 0) {
            setComercioSeleccionadoId(propios[0].id);
            const histData = await cargarHistorialComercio(supabase, propios[0].id);
            setHistorial(histData);
          }
        }
      }
      setCargando(false);
    };

    cargarDatos();
  }, [cargarHistorialComercio]);

  // Al cambiar el comercio seleccionado (si un propietario tiene mas de uno)
  const manejarCambioComercio = async (nuevoId) => {
    setComercioSeleccionadoId(nuevoId);
    setConfirmacionPendiente(null);
    setMensajeConfirmado("");
    setAvisoDemora("");
    const supabase = obtenerClienteSupabase();
    if (!supabase || !nuevoId) return;
    const histData = await cargarHistorialComercio(supabase, nuevoId);
    setHistorial(histData);
  };

  // Polling controlado mientras el webhook procesa la acreditacion en Backend
  useEffect(() => {
    if (!confirmacionPendiente) return;

    let cancelado = false;
    let intentos = 0;

    const verificarConfirmacion = async () => {
      if (cancelado) return;
      intentos += 1;

      const { comercio, historial: histActual } = await recargarEstadoComercio(
        confirmacionPendiente.comercioId
      );

      if (cancelado) return;

      const confirmado = detectarConfirmacionBackend({
        comercioAnterior: confirmacionPendiente.comercioSnapshot,
        comercioActual: comercio,
        historialActual: histActual,
        paymentIntentId: confirmacionPendiente.paymentIntentId,
      });

      if (confirmado) {
        setConfirmacionPendiente(null);
        setAvisoDemora("");
        setMensajeConfirmado(
          `Afiliación acreditada por el servidor. Nueva vigencia hasta ${formatearFechaVigencia(
            comercio?.afiliacion_vigente_hasta
          )}.`
        );
        return;
      }

      if (intentos >= MAX_INTENTOS_CONFIRMACION) {
        setAvisoDemora(
          "El pago fue recibido por Stripe, pero el servidor aún no refleja la acreditación. Usa el botón «Actualizar estado» en unos momentos."
        );
        return;
      }

      timerId = setTimeout(verificarConfirmacion, INTERVALO_POLLING_MS);
    };

    let timerId = setTimeout(verificarConfirmacion, INTERVALO_POLLING_MS);

    return () => {
      cancelado = true;
      clearTimeout(timerId);
    };
  }, [confirmacionPendiente, recargarEstadoComercio]);

  const actualizarManualmente = async () => {
    const idActual = confirmacionPendiente?.comercioId || comercioSeleccionadoId;
    if (!idActual) return;
    setActualizando(true);
    const { comercio, historial: histActual } = await recargarEstadoComercio(idActual);

    if (
      confirmacionPendiente &&
      detectarConfirmacionBackend({
        comercioAnterior: confirmacionPendiente.comercioSnapshot,
        comercioActual: comercio,
        historialActual: histActual,
        paymentIntentId: confirmacionPendiente.paymentIntentId,
      })
    ) {
      setConfirmacionPendiente(null);
      setAvisoDemora("");
      setMensajeConfirmado(
        `Afiliación acreditada por el servidor. Nueva vigencia hasta ${formatearFechaVigencia(
          comercio?.afiliacion_vigente_hasta
        )}.`
      );
    }
    setActualizando(false);
  };

  if (cargando) {
    return <p className="text-slate-500 p-4">Cargando sección de pagos...</p>;
  }

  // ==========================================
  // VISTA 1: ADMINISTRADOR (SOLO LECTURA)
  // ==========================================
  if (esAdmin) {
    const evaluados = comercios.map((c) => ({
      comercio: c,
      estado: evaluarEstadoAfiliacion(c),
    }));
    const vigentes = evaluados.filter((e) => e.estado.vigente).length;
    const vencidosOSinAcreditar = evaluados.length - vigentes;
    const suspendidos = evaluados.filter((e) => e.estado.suspendidoAdministrativamente).length;

    return (
      <div>
        <h1 className="text-2xl font-bold mb-6 text-slate-800">Control de Pagos y Adeudos (VIEX)</h1>

        {errorCarga && (
          <div className="mb-4 p-3 rounded-lg bg-red-50 text-red-700 text-sm font-medium border border-red-200">
            {errorCarga}
          </div>
        )}

        <div className="grid grid-cols-1 md:grid-cols-3 gap-4 mb-6">
          <div className="bg-white rounded-xl shadow p-5 border-l-4 border-red-500">
            <p className="text-sm text-slate-500 font-medium">Suspendidos administrativamente</p>
            <p className="text-2xl font-bold text-slate-800 mt-1">{suspendidos}</p>
          </div>
          <div className="bg-white rounded-xl shadow p-5 border-l-4 border-green-500">
            <p className="text-sm text-slate-500 font-medium">Afiliación vigente</p>
            <p className="text-2xl font-bold text-green-700 mt-1">{vigentes}</p>
          </div>
          <div className="bg-white rounded-xl shadow p-5 border-l-4 border-amber-500">
            <p className="text-sm text-slate-500 font-medium">Vencidas / Sin acreditar</p>
            <p className="text-2xl font-bold text-amber-600 mt-1">{vencidosOSinAcreditar}</p>
          </div>
        </div>

        <div className="bg-white rounded-xl shadow overflow-x-auto mb-8">
          <table className="w-full text-left border-collapse">
            <thead>
              <tr className="bg-slate-50 border-b text-xs uppercase text-slate-500">
                <th className="p-4">Negocio</th>
                <th className="p-4">Afiliación</th>
                <th className="p-4">Vigencia</th>
                <th className="p-4">Estado administrativo</th>
              </tr>
            </thead>
            <tbody className="divide-y text-sm">
              {evaluados.length === 0 ? (
                <tr>
                  <td colSpan="4" className="p-6 text-center text-slate-500">
                    No hay negocios registrados aún.
                  </td>
                </tr>
              ) : (
                evaluados.map(({ comercio: c, estado }) => (
                  <tr key={c.id} className="hover:bg-slate-50">
                    <td className="p-4">
                      <p className="font-bold text-slate-800">{c.nombre}</p>
                      <p className="text-xs text-slate-500">{c.categoria || "Sin giro"}</p>
                    </td>
                    <td className="p-4">
                      <span
                        className={`inline-block px-2.5 py-1 rounded-full text-xs font-semibold ${claseInsigniaAfiliacion(
                          estado.codigo
                        )}`}
                      >
                        {estado.etiqueta}
                      </span>
                    </td>
                    <td className="p-4 text-slate-600">
                      {estado.vigenteHasta
                        ? formatearFechaVigencia(estado.vigenteHasta)
                        : "Sin registro"}
                    </td>
                    <td className="p-4">
                      <span
                        className={`inline-block px-2.5 py-1 rounded-full text-xs font-semibold ${
                          estado.suspendidoAdministrativamente
                            ? "bg-red-100 text-red-700"
                            : "bg-green-100 text-green-700"
                        }`}
                      >
                        {estado.suspendidoAdministrativamente ? "Suspendido" : "Habilitado"}
                      </span>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        <h2 className="text-xl font-bold mb-4 text-slate-800">Historial de Pagos Recibidos (Stripe)</h2>
        <div className="bg-white rounded-xl shadow overflow-x-auto">
          <table className="w-full text-left border-collapse">
            <thead>
              <tr className="bg-slate-50 border-b text-xs uppercase text-slate-500">
                <th className="p-4">Negocio</th>
                <th className="p-4">Fecha</th>
                <th className="p-4">Monto (MXN)</th>
                <th className="p-4">Estado</th>
              </tr>
            </thead>
            <tbody className="divide-y text-sm">
              {historial.length === 0 ? (
                <tr>
                  <td colSpan="4" className="p-6 text-center text-slate-500">
                    Aún no hay pagos registrados desde Stripe.
                  </td>
                </tr>
              ) : (
                historial.map((h) => (
                  <tr key={h.id} className="hover:bg-slate-50">
                    <td className="p-4 font-bold text-slate-800">
                      {h.comercios?.nombre || "Negocio"}
                    </td>
                    <td className="p-4 text-slate-600">
                      <p>{formatearFechaCorta(h.fecha)}</p>
                      <p className="text-xs text-slate-500">
                        {h.periodo_inicio && h.periodo_fin
                          ? `${formatearFechaCorta(h.periodo_inicio)} – ${formatearFechaCorta(
                              h.periodo_fin
                            )}`
                          : "Registro histórico"}
                      </p>
                    </td>
                    <td className="p-4 font-mono font-bold text-green-700">
                      ${Number(h.monto).toLocaleString("es-MX", { minimumFractionDigits: 2 })}
                    </td>
                    <td className="p-4">
                      <span className="inline-block px-2.5 py-1 rounded-full text-xs font-semibold bg-green-100 text-green-700">
                        {h.estado}
                      </span>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  // ==========================================
  // VISTA 2: NEGOCIOS REGISTRADOS (TARJETA EMBEBIDA)
  // ==========================================
  const miComercio = comercios.find((c) => c.id === comercioSeleccionadoId) || comercios[0] || null;
  const estadoAfiliacion = miComercio ? evaluarEstadoAfiliacion(miComercio) : null;

  return (
    <div className="max-w-xl">
      <div className="flex justify-between items-center mb-6">
        <h1 className="text-2xl font-bold text-slate-800">Mi Suscripción y Pagos</h1>
        {comercios.length > 1 && (
          <select
            aria-label="Seleccionar comercio"
            value={miComercio?.id || ""}
            onChange={(e) => manejarCambioComercio(e.target.value)}
            className="text-xs text-slate-700 bg-slate-100 px-3 py-1.5 rounded border font-medium"
          >
            {comercios.map((c) => (
              <option key={c.id} value={c.id}>
                {c.nombre}
              </option>
            ))}
          </select>
        )}
      </div>

      {(paramsUrl.sessionId || paramsUrl.cancelado) && (
        <EstadoPago sessionId={paramsUrl.sessionId} cancelado={paramsUrl.cancelado} />
      )}

      {errorCarga && (
        <div className="mb-4 p-3 rounded-lg bg-red-50 text-red-700 text-sm font-medium border border-red-200">
          {errorCarga}
        </div>
      )}

      {!miComercio ? (
        <div className="bg-amber-50 border border-amber-200 text-amber-800 p-4 rounded-xl text-sm">
          Primero registra tu negocio en la sección de <strong>Perfil</strong> para gestionar tus pagos.
        </div>
      ) : (
        <>
          <div className="bg-white rounded-xl shadow p-6 border-t-4 border-viex-blue mb-6">
            <div className="flex justify-between items-center mb-4">
              <div>
                <p className="text-xs text-slate-500 uppercase font-semibold">Negocio</p>
                <h2 className="text-xl font-bold text-slate-800">{miComercio.nombre}</h2>
                <p className="text-xs text-slate-500 mt-0.5">
                  Estado administrativo:{" "}
                  <span
                    className={
                      estadoAfiliacion.suspendidoAdministrativamente
                        ? "text-red-700 font-semibold"
                        : "text-slate-700 font-medium"
                    }
                  >
                    {estadoAfiliacion.suspendidoAdministrativamente
                      ? "Suspendido administrativamente"
                      : "Habilitado"}
                  </span>
                </p>
              </div>
              <span
                className={`px-3 py-1 rounded-full text-xs font-semibold ${claseInsigniaAfiliacion(
                  estadoAfiliacion.codigo
                )}`}
              >
                {estadoAfiliacion.etiqueta}
              </span>
            </div>

            {estadoAfiliacion.suspendidoAdministrativamente && (
              <div className="mb-4 p-3 rounded-lg bg-amber-50 text-amber-800 text-xs border border-amber-200">
                Tu comercio está suspendido administrativamente de forma independiente a la vigencia
                económica; renovar tu afiliación no reactiva automáticamente su publicación.
              </div>
            )}

            <div className="bg-slate-50 rounded-lg p-4 mb-6 flex justify-between items-center border">
              <div>
                <p className="text-sm text-slate-600">Mensualidad / Renovación</p>
                {tarifaMensual?.configurada && typeof tarifaMensual?.montoMxn === "number" ? (
                  <p className="text-2xl font-bold text-slate-900">
                    ${tarifaMensual.montoMxn.toLocaleString("es-MX", { minimumFractionDigits: 2 })} MXN
                  </p>
                ) : (
                  <p className="text-sm font-semibold text-amber-700">Pendiente de configuración</p>
                )}
              </div>
              <div className="text-right text-xs text-slate-500">
                <p>{estadoAfiliacion.vencida ? "Venció el:" : "Vigente hasta:"}</p>
                <p className="font-medium text-slate-700">
                  {estadoAfiliacion.vigenteHasta
                    ? formatearFechaVigencia(estadoAfiliacion.vigenteHasta)
                    : "Sin acreditar"}
                </p>
              </div>
            </div>

            {confirmacionPendiente && (
              <div
                role="status"
                className="mb-4 p-3 rounded-lg bg-blue-50 text-blue-700 text-sm font-medium border border-blue-200 flex items-center justify-between gap-3"
              >
                <span>
                  {avisoDemora ||
                    "Confirmación pendiente: Stripe recibió el pago; esperando acreditación del servidor..."}
                </span>
                <button
                  type="button"
                  onClick={actualizarManualmente}
                  disabled={actualizando}
                  className="shrink-0 bg-viex-blue text-white px-3 py-1 rounded text-xs font-medium disabled:opacity-60"
                >
                  {actualizando ? "Consultando..." : "Actualizar"}
                </button>
              </div>
            )}

            {mensajeConfirmado && (
              <div className="mb-4 p-3 rounded-lg bg-green-50 text-green-800 text-sm font-medium border border-green-200">
                {mensajeConfirmado}
              </div>
            )}

            {stripePromise ? (
              <Elements stripe={stripePromise}>
                <FormularioTarjetaEmbebido
                  miComercio={miComercio}
                  tarifaMensual={tarifaMensual}
                  bloqueadoPorConfirmacion={Boolean(confirmacionPendiente)}
                  onPagoEnviadoAStripe={({ paymentIntentId, comercioSnapshot }) => {
                    setMensajeConfirmado("");
                    setAvisoDemora("");
                    setConfirmacionPendiente({
                      comercioId: miComercio.id,
                      paymentIntentId,
                      comercioSnapshot,
                    });
                  }}
                />
              </Elements>
            ) : (
              <p className="text-sm text-red-600">
                Falta configurar NEXT_PUBLIC_STRIPE_PUBLISHABLE_KEY en las variables de entorno.
              </p>
            )}

            <p className="text-xs text-center text-slate-400 mt-3">
              Pagos procesados de forma segura con Stripe. Renovación manual sin cobros recurrentes.
            </p>
          </div>

          {historial.length > 0 && (
            <div className="bg-white rounded-xl shadow p-6">
              <h3 className="text-lg font-bold text-slate-800 mb-3">Mis pagos realizados</h3>
              <div className="divide-y text-sm">
                {historial.map((h) => (
                  <div key={h.id} className="py-2.5 flex justify-between items-center">
                    <div>
                      <span className="text-slate-600">{formatearFechaCorta(h.fecha)}</span>
                      <p className="text-xs text-slate-500">
                        {h.periodo_inicio && h.periodo_fin
                          ? `${formatearFechaCorta(h.periodo_inicio)} – ${formatearFechaCorta(
                              h.periodo_fin
                            )}`
                          : "Registro histórico"}
                      </p>
                    </div>
                    <span className="font-mono font-bold text-green-700">
                      ${Number(h.monto).toLocaleString("es-MX", { minimumFractionDigits: 2 })} MXN
                    </span>
                  </div>
                ))}
              </div>
            </div>
          )}
        </>
      )}
    </div>
  );
}
