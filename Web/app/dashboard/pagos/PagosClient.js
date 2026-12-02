"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";
import { loadStripe } from "@stripe/stripe-js";
import { Elements, CardElement, useStripe, useElements } from "@stripe/react-stripe-js";

const stripePromise = process.env.NEXT_PUBLIC_STRIPE_PUBLISHABLE_KEY
  ? loadStripe(process.env.NEXT_PUBLIC_STRIPE_PUBLISHABLE_KEY)
  : null;

function FormularioTarjetaEmbebido({ miComercio, montoVisual, onPagoExitoso }) {
  const stripe = useStripe();
  const elements = useElements();
  const [titular, setTitular] = useState("");
  const [procesando, setProcesando] = useState(false);
  const [errorCard, setErrorCard] = useState("");

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!stripe || !elements) return;

    setProcesando(true);
    setErrorCard("");

    try {
      const supabase = createBrowserClient(
        process.env.NEXT_PUBLIC_SUPABASE_URL,
        process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
      );
      const { data: { session } } = await supabase.auth.getSession();

      if (!session?.access_token) {
        setErrorCard("Tu sesión expiró. Vuelve a iniciar sesión.");
        setProcesando(false);
        return;
      }

      const res = await fetch("/api/create-payment-intent", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({
          comercioId: miComercio?.id,
          concepto: `Suscripción VIEX - ${miComercio?.nombre || "Negocio"}`,
          monto: montoVisual,
        }),
      });

      const data = await res.json();
      if (!data.clientSecret) {
        setErrorCard(data.error || "No se pudo preparar el cobro.");
        setProcesando(false);
        return;
      }

      const cardElement = elements.getElement(CardElement);
      const { error, paymentIntent } = await stripe.confirmCardPayment(data.clientSecret, {
        payment_method: {
          card: cardElement,
          billing_details: { name: titular || miComercio?.nombre || "Cliente VIEX" },
        },
      });

      if (error) {
        setErrorCard(error.message || "La tarjeta fue rechazada.");
      } else if (paymentIntent?.status === "succeeded") {
        cardElement.clear();
        setTitular("");
        onPagoExitoso(montoVisual);
      }
    } catch (err) {
      setErrorCard("Error de conexión al procesar la tarjeta.");
    }

    setProcesando(false);
  };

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
        disabled={!stripe || procesando}
        className="w-full bg-indigo-600 hover:bg-indigo-700 text-white font-semibold py-3 rounded-lg transition disabled:bg-slate-400"
      >
        {procesando
          ? "Procesando tarjeta..."
          : `Pagar $${montoVisual.toLocaleString("es-MX")} MXN`}
      </button>
    </form>
  );
}

export default function PagosClient({ searchParams }) {
  const [comercios, setComercios] = useState([]);
  const [misComercios, setMisComercios] = useState([]);
  const [comercioId, setComercioId] = useState("");
  const [historial, setHistorial] = useState([]);
  const [esAdmin, setEsAdmin] = useState(false);
  const [cargando, setCargando] = useState(true);
  const [editandoId, setEditandoId] = useState(null);
  const [formPago, setFormPago] = useState({ estado_pago: "Pendiente", monto_adeudo: 0 });
  const [mensaje, setMensaje] = useState("");
  const [pagoCompletadoMsg, setPagoCompletadoMsg] = useState("");

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  useEffect(() => {
    const cargarDatos = async () => {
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

      if (admin) {
        const { data, error } = await supabase
          .from("comercios")
          .select("id, nombre, categoria, estado_pago, monto_adeudo, ultimo_pago")
          .order("id", { ascending: true });

        if (!error && data) setComercios(data);

        const { data: histData } = await supabase
          .from("historial_pagos")
          .select("id, monto, estado, fecha, comercios(nombre)")
          .order("fecha", { ascending: false });

        if (histData) setHistorial(histData);
      } else {
        const { data, error } = await supabase
          .from("comercios")
          .select("id, nombre, activo, estado_pago, monto_adeudo, ultimo_pago")
          .or(`usuario_id.eq.${user.id},auth_id.eq.${user.id}`)
          .order("nombre", { ascending: true });

        if (!error && data && data.length > 0) {
          setMisComercios(data);
          setComercioId(String(data[0].id));

          const idsComercios = data.map((c) => c.id);
          const { data: histData } = await supabase
            .from("historial_pagos")
            .select("id, comercio_id, monto, estado, fecha")
            .in("comercio_id", idsComercios)
            .order("fecha", { ascending: false });

          if (histData) setHistorial(histData);
        }
      }
      setCargando(false);
    };

    cargarDatos();
  }, []);

  const iniciarEdicion = (comercio) => {
    setEditandoId(comercio.id);
    setFormPago({
      estado_pago: comercio.estado_pago || "Pendiente",
      monto_adeudo: comercio.monto_adeudo || 0,
    });
    setMensaje("");
  };

  const guardarCambios = async (id) => {
    const supabase = getSupabase();
    const hoy = new Date().toISOString().split("T")[0];
    const nuevoMonto = Number(formPago.monto_adeudo) || 0;

    let estadoFinal = formPago.estado_pago;
    if (nuevoMonto > 0 && estadoFinal === "Pagado") {
      estadoFinal = "Pendiente";
    } else if (nuevoMonto === 0 && estadoFinal !== "Vencido") {
      estadoFinal = "Pagado";
    }

    const datosActualizar = {
      estado_pago: estadoFinal,
      monto_adeudo: nuevoMonto,
      ...(estadoFinal === "Pagado" ? { ultimo_pago: hoy } : {}),
    };

    const { error } = await supabase.from("comercios").update(datosActualizar).eq("id", id);

    if (error) {
      setMensaje(`Error al guardar: ${error.message}`);
    } else {
      setComercios(comercios.map((c) => (c.id === id ? { ...c, ...datosActualizar } : c)));
      setEditandoId(null);
      setMensaje("Registro de pago actualizado.");
    }
  };

  const marcarPagadoRapido = async (id) => {
    const supabase = getSupabase();
    const hoy = new Date().toISOString().split("T")[0];

    const datosActualizar = { estado_pago: "Pagado", monto_adeudo: 0, ultimo_pago: hoy };
    const { error } = await supabase.from("comercios").update(datosActualizar).eq("id", id);

    if (!error) {
      setComercios(comercios.map((c) => (c.id === id ? { ...c, ...datosActualizar } : c)));
      setMensaje("Pago registrado correctamente.");
    }
  };

  if (cargando) {
    return <p className="text-slate-500 p-4">Cargando sección de pagos...</p>;
  }

  // ==========================================
  // VISTA 1: ADMINISTRADOR (viexcomercio@gmail.com)
  // ==========================================
  if (esAdmin) {
    const totalPorCobrar = comercios.reduce((acc, c) => acc + (Number(c.monto_adeudo) || 0), 0);
    const negociosPagados = comercios.filter((c) => c.estado_pago === "Pagado").length;
    const negociosPendientes = comercios.length - negociosPagados;

    return (
      <div>
        <h1 className="text-2xl font-bold mb-6 text-slate-800">Control de Pagos y Adeudos (VIEX)</h1>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-4 mb-6">
          <div className="bg-white rounded-xl shadow p-5 border-l-4 border-red-500">
            <p className="text-sm text-slate-500 font-medium">Total por cobrar</p>
            <p className="text-2xl font-bold text-slate-800 mt-1">
              ${totalPorCobrar.toLocaleString("es-MX", { minimumFractionDigits: 2 })}
            </p>
          </div>
          <div className="bg-white rounded-xl shadow p-5 border-l-4 border-green-500">
            <p className="text-sm text-slate-500 font-medium">Al corriente (Pagado)</p>
            <p className="text-2xl font-bold text-green-700 mt-1">{negociosPagados}</p>
          </div>
          <div className="bg-white rounded-xl shadow p-5 border-l-4 border-amber-500">
            <p className="text-sm text-slate-500 font-medium">Con adeudo / Pendientes</p>
            <p className="text-2xl font-bold text-amber-600 mt-1">{negociosPendientes}</p>
          </div>
        </div>

        {mensaje && (
          <div className="mb-4 p-3 rounded-lg bg-blue-50 text-blue-700 text-sm font-medium border border-blue-200">
            {mensaje}
          </div>
        )}

        <div className="bg-white rounded-xl shadow overflow-x-auto mb-8">
          <table className="w-full text-left border-collapse">
            <thead>
              <tr className="bg-slate-50 border-b text-xs uppercase text-slate-500">
                <th className="p-4">Negocio</th>
                <th className="p-4">Estado</th>
                <th className="p-4">Adeudo (MXN)</th>
                <th className="p-4">Último pago</th>
                <th className="p-4 text-right">Acciones</th>
              </tr>
            </thead>
            <tbody className="divide-y text-sm">
              {comercios.length === 0 ? (
                <tr>
                  <td colSpan="5" className="p-6 text-center text-slate-500">
                    No hay negocios registrados aún.
                  </td>
                </tr>
              ) : (
                comercios.map((c) => {
                  const estaEditando = editandoId === c.id;
                  return (
                    <tr key={c.id} className="hover:bg-slate-50">
                      <td className="p-4">
                        <p className="font-bold text-slate-800">{c.nombre}</p>
                        <p className="text-xs text-slate-500">{c.categoria || "Sin giro"}</p>
                      </td>
                      <td className="p-4">
                        {estaEditando ? (
                          <select
                            value={formPago.estado_pago}
                            onChange={(e) => setFormPago({ ...formPago, estado_pago: e.target.value })}
                            className="border rounded p-1.5 text-sm bg-white"
                          >
                            <option value="Pendiente">Pendiente</option>
                            <option value="Pagado">Pagado</option>
                            <option value="Vencido">Vencido</option>
                          </select>
                        ) : (
                          <span
                            className={`inline-block px-2.5 py-1 rounded-full text-xs font-semibold ${
                              c.estado_pago === "Pagado"
                                ? "bg-green-100 text-green-700"
                                : c.estado_pago === "Vencido"
                                ? "bg-red-100 text-red-700"
                                : "bg-amber-100 text-amber-700"
                            }`}
                          >
                            {c.estado_pago || "Pendiente"}
                          </span>
                        )}
                      </td>
                      <td className="p-4 font-mono">
                        {estaEditando ? (
                          <input
                            type="number"
                            min="0"
                            step="0.01"
                            value={formPago.monto_adeudo}
                            onChange={(e) => {
                              const valor = e.target.value;
                              setFormPago({
                                ...formPago,
                                monto_adeudo: valor,
                                estado_pago:
                                  Number(valor) > 0 && formPago.estado_pago === "Pagado"
                                    ? "Pendiente"
                                    : formPago.estado_pago,
                              });
                            }}
                            className="border rounded p-1.5 w-28 text-sm"
                          />
                        ) : (
                          <span className={Number(c.monto_adeudo) > 0 ? "text-red-600 font-bold" : "text-slate-600"}>
                            ${(Number(c.monto_adeudo) || 0).toLocaleString("es-MX", { minimumFractionDigits: 2 })}
                          </span>
                        )}
                      </td>
                      <td className="p-4 text-slate-600">{c.ultimo_pago || "Sin registro"}</td>
                      <td className="p-4 text-right space-x-2">
                        {estaEditando ? (
                          <>
                            <button
                              onClick={() => guardarCambios(c.id)}
                              className="bg-viex-blue text-white px-3 py-1 rounded text-xs font-medium"
                            >
                              Guardar
                            </button>
                            <button
                              onClick={() => setEditandoId(null)}
                              className="bg-slate-200 text-slate-700 px-3 py-1 rounded text-xs font-medium"
                            >
                              Cancelar
                            </button>
                          </>
                        ) : (
                          <>
                            <button
                              onClick={() => iniciarEdicion(c)}
                              className="text-viex-blue hover:underline font-medium text-xs"
                            >
                              Editar adeudo
                            </button>
                            {c.estado_pago !== "Pagado" && (
                              <button
                                onClick={() => marcarPagadoRapido(c.id)}
                                className="bg-green-600 text-white px-2.5 py-1 rounded text-xs font-medium hover:bg-green-700"
                              >
                                Marcar pagado
                              </button>
                            )}
                          </>
                        )}
                      </td>
                    </tr>
                  );
                })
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
                      {new Date(h.fecha).toLocaleDateString("es-MX")}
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
  const miComercio =
    misComercios.find((c) => String(c.id) === String(comercioId)) ||
    misComercios[0] ||
    null;

  const historialDelNegocio = miComercio
    ? historial.filter((h) => String(h.comercio_id) === String(miComercio.id))
    : [];

  const montoVisual = Number(miComercio?.monto_adeudo) >= 10 ? Number(miComercio.monto_adeudo) : 499;

  return (
    <div className="max-w-xl">
      <div className="flex flex-col sm:flex-row justify-between sm:items-center gap-3 mb-6">
        <h1 className="text-2xl font-bold text-slate-800">Mi Suscripción y Pagos</h1>

        {misComercios.length > 1 && (
          <div className="flex items-center gap-2">
            <span className="text-xs font-medium text-slate-500">Comercio:</span>
            <select
              value={comercioId}
              onChange={(e) => {
                setComercioId(e.target.value);
                setPagoCompletadoMsg("");
              }}
              className="text-xs text-slate-700 bg-slate-100 px-3 py-1.5 rounded border font-medium"
            >
              {misComercios.map((com) => (
                <option key={com.id} value={com.id}>
                  {com.nombre} {!com.activo ? "(Inactivo)" : ""} — {com.estado_pago || "Pendiente"}
                </option>
              ))}
            </select>
          </div>
        )}
      </div>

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
              </div>
              <span
                className={`px-3 py-1 rounded-full text-xs font-semibold ${
                  miComercio.estado_pago === "Pagado"
                    ? "bg-green-100 text-green-700"
                    : miComercio.estado_pago === "Vencido"
                    ? "bg-red-100 text-red-700"
                    : "bg-amber-100 text-amber-700"
                }`}
              >
                {miComercio.estado_pago || "Pendiente"}
              </span>
            </div>

            <div className="bg-slate-50 rounded-lg p-4 mb-6 flex justify-between items-center border">
              <div>
                <p className="text-sm text-slate-600">
                  {Number(miComercio.monto_adeudo) >= 10 ? "Saldo pendiente" : "Mensualidad / Renovación"}
                </p>
                <p className="text-2xl font-bold text-slate-900">
                  ${montoVisual.toLocaleString("es-MX", { minimumFractionDigits: 2 })} MXN
                </p>
              </div>
              <div className="text-right text-xs text-slate-500">
                <p>Último pago:</p>
                <p className="font-medium text-slate-700">{miComercio.ultimo_pago || "Sin registro"}</p>
              </div>
            </div>

            {pagoCompletadoMsg && (
              <div className="mb-4 p-3 rounded-lg bg-green-50 text-green-800 text-sm font-medium border border-green-200">
                {pagoCompletadoMsg}
              </div>
            )}

            {stripePromise ? (
              <Elements stripe={stripePromise} key={miComercio.id}>
                <FormularioTarjetaEmbebido
                  miComercio={miComercio}
                  montoVisual={montoVisual}
                  onPagoExitoso={(montoPagado) => {
                    const hoy = new Date().toISOString().split("T")[0];
                    setMisComercios((prev) =>
                      prev.map((c) =>
                        c.id === miComercio.id
                          ? { ...c, estado_pago: "Pagado", monto_adeudo: 0, ultimo_pago: hoy }
                          : c
                      )
                    );
                    setHistorial([
                      {
                        id: Date.now(),
                        comercio_id: miComercio.id,
                        monto: montoPagado,
                        fecha: new Date().toISOString(),
                      },
                      ...historial,
                    ]);
                    setPagoCompletadoMsg(
                      `¡Pago aprobado para ${miComercio.nombre}! Puedes seleccionar otro negocio arriba o ingresar otra tarjeta.`
                    );
                  }}
                />
              </Elements>
            ) : (
              <p className="text-sm text-red-600">
                Falta configurar NEXT_PUBLIC_STRIPE_PUBLISHABLE_KEY en las variables de entorno.
              </p>
            )}

            <p className="text-xs text-center text-slate-400 mt-3">
              Pagos procesados de forma segura con Stripe. Puedes usar cualquier tarjeta de crédito o débito.
            </p>
          </div>

          {historialDelNegocio.length > 0 && (
            <div className="bg-white rounded-xl shadow p-6">
              <h3 className="text-lg font-bold text-slate-800 mb-3">
                Mis pagos realizados ({miComercio.nombre})
              </h3>
              <div className="divide-y text-sm">
                {historialDelNegocio.map((h) => (
                  <div key={h.id} className="py-2.5 flex justify-between items-center">
                    <span className="text-slate-600">
                      {new Date(h.fecha).toLocaleDateString("es-MX")}
                    </span>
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