"use client";
import { useState, useEffect } from "react";
import { createBrowserClient } from "@supabase/ssr";

export default function PagosClient({ searchParams }) {
  const [comercios, setComercios] = useState([]);
  const [miComercio, setMiComercio] = useState(null);
  const [historial, setHistorial] = useState([]);
  const [esAdmin, setEsAdmin] = useState(false);
  const [cargando, setCargando] = useState(true);
  const [editandoId, setEditandoId] = useState(null);
  const [formPago, setFormPago] = useState({ estado_pago: "Pendiente", monto_adeudo: 0 });
  const [mensaje, setMensaje] = useState("");
  const [procesandoStripe, setProcesandoStripe] = useState(false);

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

        // Trae el historial global de pagos con el nombre del comercio
        const { data: histData } = await supabase
          .from("historial_pagos")
          .select("id, monto, estado, fecha, comercios(nombre)")
          .order("fecha", { ascending: false });

        if (histData) setHistorial(histData);
      } else {
        const { data, error } = await supabase
          .from("comercios")
          .select("id, nombre, estado_pago, monto_adeudo, ultimo_pago")
          .eq("usuario_id", user.id)
          .limit(1)
          .single();

        if (!error && data) {
          setMiComercio(data);

          // Trae únicamente los pagos de este negocio
          const { data: histData } = await supabase
            .from("historial_pagos")
            .select("id, monto, estado, fecha")
            .eq("comercio_id", data.id)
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

    const datosActualizar = {
      estado_pago: formPago.estado_pago,
      monto_adeudo: Number(formPago.monto_adeudo) || 0,
      ...(formPago.estado_pago === "Pagado" ? { ultimo_pago: hoy } : {}),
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

  const pagarConStripe = async () => {
    setProcesandoStripe(true);
    setMensaje("");
    try {
      const supabase = getSupabase();
      const { data: { session } } = await supabase.auth.getSession();

      if (!session?.access_token) {
        setMensaje("Tu sesión expiró. Vuelve a iniciar sesión.");
        setProcesandoStripe(false);
        return;
      }

      const montoAPagar = Number(miComercio?.monto_adeudo) >= 10 ? Number(miComercio.monto_adeudo) : 499;

      const res = await fetch("/api/checkout", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${session.access_token}`,
        },
        body: JSON.stringify({
          comercioId: miComercio?.id,
          concepto: `Suscripción VIEX - ${miComercio?.nombre || "Negocio"}`,
          monto: montoAPagar,
        }),
      });
      const data = await res.json();
      if (data.url) {
        window.location.href = data.url;
      } else {
        setMensaje(data.error || "No se pudo iniciar el pago con Stripe. Verifica tu configuración.");
      }
    } catch (error) {
      setMensaje("Error al conectar con Stripe.");
    }
    setProcesandoStripe(false);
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
                            onChange={(e) => setFormPago({ ...formPago, monto_adeudo: e.target.value })}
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

        {/* Historial de pagos recibidos vía Stripe */}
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
  // VISTA 2: NEGOCIOS REGISTRADOS (STRIPE)
  // ==========================================
  const montoVisual = Number(miComercio?.monto_adeudo) >= 10 ? Number(miComercio.monto_adeudo) : 499;

  return (
    <div className="max-w-xl">
      <h1 className="text-2xl font-bold mb-6 text-slate-800">Mi Suscripción y Pagos</h1>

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

            {mensaje && (
              <div className="mb-4 p-3 rounded-lg bg-red-50 text-red-700 text-sm font-medium border border-red-200">
                {mensaje}
              </div>
            )}

            <button
              onClick={pagarConStripe}
              disabled={procesandoStripe}
              className="w-full bg-indigo-600 hover:bg-indigo-700 text-white font-semibold py-3 rounded-lg transition disabled:bg-slate-400"
            >
              {procesandoStripe
                ? "Redirigiendo a Stripe..."
                : `Pagar $${montoVisual.toLocaleString("es-MX")} MXN con Stripe`}
            </button>
            <p className="text-xs text-center text-slate-400 mt-3">
              Pagos procesados de forma segura con Stripe.
            </p>
          </div>

          {historial.length > 0 && (
            <div className="bg-white rounded-xl shadow p-6">
              <h3 className="text-lg font-bold text-slate-800 mb-3">Mis pagos realizados</h3>
              <div className="divide-y text-sm">
                {historial.map((h) => (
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