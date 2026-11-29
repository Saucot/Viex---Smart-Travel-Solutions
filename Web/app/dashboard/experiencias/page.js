"use client";
import { useState, useEffect, useCallback } from "react";
import { createBrowserClient } from "@supabase/ssr";
import {
  EXPERIENCIA_LIMITES,
  cargarComerciosUsuarioExperiencias,
  listarExperienciasComercio,
  crearExperiencia,
  editarExperiencia,
  publicarExperiencia,
  desactivarExperiencia,
  esExperienciaGratuita,
  formatearCostoExperiencia,
  obtenerEstadoExperiencia,
  validarCostoEstimado,
} from "../../../lib/experiencias";
import {
  evaluarEstadoAfiliacion,
  formatearFechaCorta,
} from "../../../lib/afiliacion-estado";

const FORMULARIO_VACIO = {
  titulo: "",
  descripcion: "",
  costo_estimado: "0",
};

function obtenerClienteSupabase() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) return null;
  return createBrowserClient(url, key);
}

export default function ExperienciasPage() {
  const [userId, setUserId] = useState(null);
  const [comercios, setComercios] = useState([]);
  const [comercioId, setComercioId] = useState("");
  const [experiencias, setExperiencias] = useState([]);

  const [formulario, setFormulario] = useState(FORMULARIO_VACIO);
  const [erroresCampo, setErroresCampo] = useState({});
  const [editandoId, setEditandoId] = useState(null);
  const [filtroEstado, setFiltroEstado] = useState("todas");

  const [cargandoInicial, setCargandoInicial] = useState(true);
  const [cargandoLista, setCargandoLista] = useState(false);
  const [guardando, setGuardando] = useState(false);
  const [procesandoEstadoId, setProcesandoEstadoId] = useState(null);

  const [avisoError, setAvisoError] = useState(null);
  const [mensajeExito, setMensajeExito] = useState("");

  const comercioActual = comercios.find((c) => c.id === comercioId) || null;
  const estadoAfiliacion = comercioActual ? evaluarEstadoAfiliacion(comercioActual) : null;

  useEffect(() => {
    let cancelado = false;

    const inicializar = async () => {
      setCargandoInicial(true);
      setAvisoError(null);

      const supabase = obtenerClienteSupabase();
      const resultado = await cargarComerciosUsuarioExperiencias(supabase);

      if (cancelado) return;

      if (!resultado.ok) {
        setAvisoError(resultado.error);
        setComercios([]);
        setComercioId("");
        setCargandoInicial(false);
        return;
      }

      setUserId(resultado.user.id);
      setComercios(resultado.comercios);
      if (resultado.comercios.length > 0) {
        setComercioId(resultado.comercios[0].id);
      }
      setCargandoInicial(false);
    };

    inicializar();
    return () => {
      cancelado = true;
    };
  }, []);

  const recargarExperiencias = useCallback(async (comercioObjetivo, usuarioActual) => {
    if (!comercioObjetivo || !usuarioActual) {
      setExperiencias([]);
      return;
    }

    setCargandoLista(true);
    setAvisoError(null);
    const supabase = obtenerClienteSupabase();
    const resultado = await listarExperienciasComercio(supabase, {
      comercio: comercioObjetivo,
      userId: usuarioActual,
    });

    if (!resultado.ok) {
      setAvisoError(resultado.error);
      setExperiencias([]);
    } else {
      setExperiencias(resultado.experiencias);
    }
    setCargandoLista(false);
  }, []);

  useEffect(() => {
    if (!comercioActual || !userId) return;

    let cancelado = false;

    const cargar = async () => {
      setCargandoLista(true);
      setAvisoError(null);
      const supabase = obtenerClienteSupabase();
      const resultado = await listarExperienciasComercio(supabase, {
        comercio: comercioActual,
        userId,
      });

      if (cancelado) return;

      if (!resultado.ok) {
        setAvisoError(resultado.error);
        setExperiencias([]);
      } else {
        setExperiencias(resultado.experiencias);
      }
      setCargandoLista(false);
    };

    cargar();
    return () => {
      cancelado = true;
    };
  }, [comercioActual, userId]);

  const limpiarFormulario = () => {
    setEditandoId(null);
    setFormulario(FORMULARIO_VACIO);
    setErroresCampo({});
  };

  const manejarCambioComercio = (nuevoComercioId) => {
    setComercioId(nuevoComercioId);
    limpiarFormulario();
    setFiltroEstado("todas");
    setAvisoError(null);
    setMensajeExito("");
  };

  const manejarCambioCampo = (e) => {
    const { name, value } = e.target;
    setFormulario((prev) => ({ ...prev, [name]: value }));
    if (erroresCampo[name]) {
      setErroresCampo((prev) => {
        const copia = { ...prev };
        delete copia[name];
        return copia;
      });
    }
  };

  const manejarGuardar = async (e) => {
    e.preventDefault();
    if (!comercioActual || !userId) return;

    setGuardando(true);
    setAvisoError(null);
    setMensajeExito("");
    setErroresCampo({});

    const supabase = obtenerClienteSupabase();

    if (editandoId) {
      const resultado = await editarExperiencia(supabase, {
        comercio: comercioActual,
        userId,
        experienciaId: editandoId,
        titulo: formulario.titulo,
        descripcion: formulario.descripcion,
        costo_estimado: formulario.costo_estimado,
      });

      if (!resultado.ok) {
        if (resultado.erroresValidacion) {
          setErroresCampo(resultado.erroresValidacion);
        }
        setAvisoError(resultado.error);
        setGuardando(false);
        return;
      }

      setExperiencias((prev) =>
        prev.map((exp) => (exp.id === editandoId ? resultado.experiencia : exp))
      );
      setMensajeExito("Experiencia actualizada correctamente.");
      limpiarFormulario();
      setGuardando(false);
      return;
    }

    const resultado = await crearExperiencia(supabase, {
      comercio: comercioActual,
      userId,
      titulo: formulario.titulo,
      descripcion: formulario.descripcion,
      costo_estimado: formulario.costo_estimado,
    });

    if (!resultado.ok) {
      if (resultado.erroresValidacion) {
        setErroresCampo(resultado.erroresValidacion);
      }
      setAvisoError(resultado.error);
      setGuardando(false);
      return;
    }

    setExperiencias((prev) => [resultado.experiencia, ...prev]);
    setMensajeExito(
      "Experiencia creada como borrador. Cuando estés listo, usa «Publicar» para activarla."
    );
    limpiarFormulario();
    setGuardando(false);
  };

  const iniciarEdicion = (experiencia) => {
    setEditandoId(experiencia.id);
    setFormulario({
      titulo: experiencia.titulo || "",
      descripcion: experiencia.descripcion || "",
      costo_estimado: String(experiencia.costo_estimado ?? 0),
    });
    setErroresCampo({});
    setAvisoError(null);
    setMensajeExito("");
    if (typeof window !== "undefined") {
      window.scrollTo({ top: 0, behavior: "smooth" });
    }
  };

  const manejarCambioEstado = async (experiencia) => {
    if (!comercioActual || !userId || procesandoEstadoId) return;

    setProcesandoEstadoId(experiencia.id);
    setAvisoError(null);
    setMensajeExito("");

    const supabase = obtenerClienteSupabase();
    const resultado = experiencia.activo
      ? await desactivarExperiencia(supabase, {
          comercio: comercioActual,
          userId,
          experienciaId: experiencia.id,
        })
      : await publicarExperiencia(supabase, {
          comercio: comercioActual,
          userId,
          experienciaId: experiencia.id,
        });

    if (!resultado.ok) {
      setAvisoError(resultado.error);
      setProcesandoEstadoId(null);
      return;
    }

    setExperiencias((prev) =>
      prev.map((exp) => (exp.id === experiencia.id ? resultado.experiencia : exp))
    );
    setMensajeExito(
      resultado.experiencia.activo
        ? `La experiencia «${resultado.experiencia.titulo}» fue publicada.`
        : `La experiencia «${resultado.experiencia.titulo}» pasó a borrador (desactivada).`
    );
    setProcesandoEstadoId(null);
  };

  const totalPublicadas = experiencias.filter((e) => e.activo).length;
  const totalBorradores = experiencias.length - totalPublicadas;

  const experienciasFiltradas = experiencias.filter((e) => {
    if (filtroEstado === "publicadas") return e.activo;
    if (filtroEstado === "borradores") return !e.activo;
    return true;
  });

  const vistaPreviaCosto = validarCostoEstimado(formulario.costo_estimado);

  return (
    <>
      <div className="flex flex-col md:flex-row justify-between md:items-center gap-3 mb-6">
        <div>
          <h1 className="text-2xl font-bold text-slate-800">Experiencias comerciales</h1>
          <p className="text-sm text-slate-500">
            Administra los borradores y experiencias publicadas de tu comercio.
          </p>
        </div>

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
            {cargandoInicial
              ? "Verificando sesión..."
              : "Registra un negocio en tu Perfil primero."}
          </span>
        )}
      </div>

      {comercioActual && estadoAfiliacion && !estadoAfiliacion.vigente && (
        <div className="bg-amber-50 border border-amber-200 text-amber-800 rounded-lg p-3 mb-6 text-xs">
          <strong>{estadoAfiliacion.etiqueta}:</strong> puedes seguir creando, editando,
          publicando y desactivando tus experiencias comerciales con normalidad. La visibilidad
          pública en la app móvil dependerá de mantener tu afiliación vigente.
        </div>
      )}

      {avisoError && (
        <div
          role="alert"
          className={`p-3 rounded mb-6 text-sm font-medium border-l-4 ${
            avisoError.tipo === "permisos_escritura_pendientes"
              ? "bg-amber-50 border-amber-500 text-amber-900"
              : "bg-red-100 border-red-500 text-red-700"
          }`}
        >
          <p>{avisoError.mensaje}</p>
        </div>
      )}

      {mensajeExito && (
        <div
          role="status"
          className="bg-green-100 border-l-4 border-green-500 text-green-700 p-3 rounded mb-6 text-sm font-medium"
        >
          {mensajeExito}
        </div>
      )}

      <form
        onSubmit={manejarGuardar}
        className="bg-white rounded-xl shadow p-6 mb-8 max-w-3xl border-t-4 border-viex-blue"
      >
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-4">
          <h2 className="text-lg font-semibold text-slate-800">
            {editandoId ? "Editar experiencia" : "Nueva experiencia"}
          </h2>
          {!editandoId && (
            <span className="text-xs bg-amber-100 text-amber-800 px-2.5 py-0.5 rounded-full font-medium self-start sm:self-center">
              Se guarda como borrador
            </span>
          )}
        </div>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-4 mb-4">
          <div className="md:col-span-2">
            <div className="flex justify-between items-center mb-1">
              <label
                htmlFor="exp-titulo"
                className="block text-sm font-medium text-slate-700"
              >
                Título *
              </label>
              <span className="text-xs text-slate-400">
                {formulario.titulo.trim().length}/{EXPERIENCIA_LIMITES.tituloMax}
              </span>
            </div>
            <input
              id="exp-titulo"
              name="titulo"
              type="text"
              maxLength={EXPERIENCIA_LIMITES.tituloMax}
              value={formulario.titulo}
              onChange={manejarCambioCampo}
              disabled={!comercioActual || guardando}
              placeholder="Ej. Cata guiada de café de especialidad"
              className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm disabled:bg-slate-50"
            />
            {erroresCampo.titulo && (
              <p className="text-xs text-red-600 mt-1">{erroresCampo.titulo}</p>
            )}
          </div>

          <div>
            <label
              htmlFor="exp-costo"
              className="block text-sm font-medium text-slate-700 mb-1"
            >
              Costo estimado (MXN) *
            </label>
            <input
              id="exp-costo"
              name="costo_estimado"
              type="text"
              inputMode="decimal"
              value={formulario.costo_estimado}
              onChange={manejarCambioCampo}
              disabled={!comercioActual || guardando}
              placeholder="0.00"
              className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm disabled:bg-slate-50"
            />
            {erroresCampo.costo_estimado ? (
              <p className="text-xs text-red-600 mt-1">{erroresCampo.costo_estimado}</p>
            ) : vistaPreviaCosto.valido && vistaPreviaCosto.esGratuita ? (
              <p className="text-xs text-green-700 font-medium mt-1">
                Se mostrará como experiencia gratuita.
              </p>
            ) : (
              <p className="text-xs text-slate-500 mt-1">
                Usa 0 si la experiencia es gratuita.
              </p>
            )}
          </div>
        </div>

        <div className="mb-5">
          <div className="flex justify-between items-center mb-1">
            <label
              htmlFor="exp-descripcion"
              className="block text-sm font-medium text-slate-700"
            >
              Descripción *
            </label>
            <span className="text-xs text-slate-400">
              {formulario.descripcion.trim().length}/{EXPERIENCIA_LIMITES.descripcionMax}
            </span>
          </div>
          <textarea
            id="exp-descripcion"
            name="descripcion"
            rows={4}
            maxLength={EXPERIENCIA_LIMITES.descripcionMax}
            value={formulario.descripcion}
            onChange={manejarCambioCampo}
            disabled={!comercioActual || guardando}
            placeholder="Describe qué incluye la experiencia, duración aproximada y recomendaciones para el visitante."
            className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm disabled:bg-slate-50"
          />
          {erroresCampo.descripcion && (
            <p className="text-xs text-red-600 mt-1">{erroresCampo.descripcion}</p>
          )}
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="submit"
            disabled={!comercioActual || guardando}
            className="bg-viex-blue text-white rounded-lg px-5 py-2.5 text-sm font-medium disabled:bg-gray-400"
          >
            {guardando
              ? "Guardando..."
              : editandoId
              ? "Guardar cambios"
              : "Guardar borrador"}
          </button>
          {editandoId && (
            <button
              type="button"
              onClick={limpiarFormulario}
              disabled={guardando}
              className="bg-slate-200 text-slate-700 rounded-lg px-4 py-2.5 text-sm font-medium"
            >
              Cancelar
            </button>
          )}
        </div>
      </form>

      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 mb-4 max-w-4xl">
        <div>
          <h2 className="text-xl font-bold text-slate-800">
            Experiencias registradas ({experiencias.length})
          </h2>
          <p className="text-xs text-slate-500">
            Prefiere desactivar una experiencia para conservar su historial en lugar de eliminarla.
          </p>
        </div>

        {comercioActual && (
          <div className="flex flex-wrap items-center gap-2">
            {experiencias.length > 0 &&
              [
                { id: "todas", label: `Todas (${experiencias.length})` },
                { id: "publicadas", label: `Publicadas (${totalPublicadas})` },
                { id: "borradores", label: `Borradores (${totalBorradores})` },
              ].map((tab) => (
                <button
                  key={tab.id}
                  type="button"
                  onClick={() => setFiltroEstado(tab.id)}
                  className={`px-3 py-1 rounded text-xs font-medium transition ${
                    filtroEstado === tab.id
                      ? "bg-viex-dark text-white"
                      : "bg-slate-100 text-slate-700 hover:bg-slate-200"
                  }`}
                >
                  {tab.label}
                </button>
              ))}
            <button
              type="button"
              onClick={() => recargarExperiencias(comercioActual, userId)}
              disabled={cargandoLista}
              className="px-2.5 py-1 rounded text-xs font-medium bg-white border text-slate-600 hover:bg-slate-50 disabled:opacity-50"
            >
              Actualizar
            </button>
          </div>
        )}
      </div>

      {cargandoInicial || cargandoLista ? (
        <p className="text-slate-500">Cargando experiencias...</p>
      ) : !comercioActual ? (
        <p className="text-slate-500 bg-slate-50 p-4 rounded border max-w-4xl">
          Primero registra tu negocio en la sección de Perfil del negocio para administrar sus
          experiencias.
        </p>
      ) : experienciasFiltradas.length === 0 ? (
        <p className="text-slate-500 bg-slate-50 p-4 rounded border max-w-4xl">
          {experiencias.length === 0
            ? "Este comercio aún no tiene experiencias registradas."
            : "No hay experiencias en la categoría seleccionada."}
        </p>
      ) : (
        <ul className="space-y-3 max-w-4xl">
          {experienciasFiltradas.map((exp) => {
            const estado = obtenerEstadoExperiencia(exp);
            const gratuita = esExperienciaGratuita(exp.costo_estimado);
            const procesando = procesandoEstadoId === exp.id;

            return (
              <li
                key={exp.id}
                className={`bg-white rounded-xl shadow p-5 border-l-4 ${
                  estado.publicada ? "border-viex-blue" : "border-amber-400"
                }`}
              >
                <div className="flex flex-col md:flex-row justify-between md:items-start gap-3">
                  <div className="flex-1 min-w-0">
                    <div className="flex flex-wrap items-center gap-2">
                      <h3 className="font-bold text-slate-800 text-lg break-words">
                        {exp.titulo}
                      </h3>
                      <span
                        className={`px-2.5 py-0.5 rounded-full text-xs font-semibold ${
                          estado.publicada
                            ? "bg-green-100 text-green-700"
                            : "bg-amber-100 text-amber-800"
                        }`}
                      >
                        {estado.etiqueta}
                      </span>
                      <span
                        className={`px-2.5 py-0.5 rounded text-xs font-semibold border ${
                          gratuita
                            ? "bg-green-50 text-green-700 border-green-200"
                            : "bg-blue-50 text-blue-700 border-blue-200"
                        }`}
                      >
                        {formatearCostoExperiencia(exp.costo_estimado)}
                      </span>
                    </div>

                    <p className="text-sm text-slate-600 mt-2 whitespace-pre-line break-words">
                      {exp.descripcion}
                    </p>
                  </div>
                </div>

                <div className="flex flex-wrap items-center justify-between gap-3 mt-4 pt-3 border-t">
                  <span className="text-xs text-slate-400">
                    Creada: {formatearFechaCorta(exp.created_at)}
                  </span>

                  <div className="flex items-center gap-3">
                    <button
                      type="button"
                      onClick={() => iniciarEdicion(exp)}
                      disabled={procesando}
                      className="text-sm font-medium text-viex-blue hover:underline disabled:opacity-50"
                    >
                      Editar
                    </button>
                    <button
                      type="button"
                      onClick={() => manejarCambioEstado(exp)}
                      disabled={Boolean(procesandoEstadoId)}
                      className={`px-3 py-1 text-xs font-medium rounded disabled:opacity-60 ${
                        estado.publicada
                          ? "bg-slate-200 text-slate-700 hover:bg-slate-300"
                          : "bg-green-100 text-green-700 hover:bg-green-200"
                      }`}
                    >
                      {procesando
                        ? "Actualizando..."
                        : estado.publicada
                        ? "Desactivar"
                        : "Publicar"}
                    </button>
                  </div>
                </div>
              </li>
            );
          })}
        </ul>
      )}
    </>
  );
}
