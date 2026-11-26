"use client";

import { useState, useRef } from "react";
import dynamic from "next/dynamic";

const MapaLeaflet = dynamic(() => import("./MapaLeaflet"), {
  ssr: false,
  loading: () => (
    <div className="w-full h-80 rounded-lg bg-gray-100 flex items-center justify-center text-sm text-gray-500">
      Cargando mapa...
    </div>
  ),
});

export default function SelectorUbicacion({ valorInicial = {}, onChange }) {
  const [form, setForm] = useState({
    codigoPostal: valorInicial.codigoPostal || "",
    asentamientoId: valorInicial.asentamientoId || null,
    colonia: valorInicial.colonia || "",
    municipio: valorInicial.municipio || "",
    estado: valorInicial.estado || "",
    calle: valorInicial.calle || "",
    numeroExterior: valorInicial.numeroExterior || "",
    numeroInterior: valorInicial.numeroInterior || "",
    referencias: valorInicial.referencias || "",
    latitud: valorInicial.latitud || null,
    longitud: valorInicial.longitud || null,
  });

  const [colonias, setColonias] = useState([]);
  const [cpManual, setCpManual] = useState(false);
  const [editadosManual, setEditadosManual] = useState({});
  const [avisoCp, setAvisoCp] = useState("");
  const [cargandoCp, setCargandoCp] = useState(false);
  const abortRef = useRef(null);

  const actualizar = (cambios) => {
    setForm((prev) => {
      const siguiente = { ...prev, ...cambios };
      if (onChange) onChange(siguiente);
      return siguiente;
    });
  };

  const buscarPorCp = async (cp) => {
    if (!/^\d{5}$/.test(cp)) {
      setColonias([]);
      setCpManual(false);
      return;
    }

    setCargandoCp(true);
    setAvisoCp("");
    try {
      const res = await fetch(`/api/codigos-postales/${cp}`);
      const data = await res.json();
      const lista = data.resultados || [];
      setColonias(lista);

      if (lista.length === 0) {
        setCpManual(true);
        actualizar({ asentamientoId: null });
      } else {
        setCpManual(false);
        const primero = lista[0];
        actualizar({
          asentamientoId: primero.id,
          colonia: primero.asentamiento,
          municipio: primero.municipio,
          estado: primero.estado,
        });
      }
    } catch {
      setCpManual(true);
    } finally {
      setCargandoCp(false);
    }
  };

  const manejarPinMapa = async (lat, lon) => {
    actualizar({ latitud: lat, longitud: lon });

    if (abortRef.current) abortRef.current.abort();
    const controller = new AbortController();
    abortRef.current = controller;

    try {
      const res = await fetch("/api/ubicaciones/reverse", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ lat, lon }),
        signal: controller.signal,
      });

      if (!res.ok) return;
      const { sugerencia } = await res.json();
      if (!sugerencia) return;

      const cambios = {};
      if (!editadosManual.calle && sugerencia.calle) cambios.calle = sugerencia.calle;
      if (!editadosManual.numeroExterior && sugerencia.numeroExterior) {
        cambios.numeroExterior = sugerencia.numeroExterior;
      }

      if (sugerencia.codigoPostal && /^\d{5}$/.test(sugerencia.codigoPostal)) {
        if (form.codigoPostal && form.codigoPostal !== sugerencia.codigoPostal) {
          setAvisoCp(
            `El punto en el mapa sugiere el C.P. ${sugerencia.codigoPostal}, distinto al C.P. ${form.codigoPostal} seleccionado.`
          );
        } else {
          setAvisoCp("");
          if (!form.codigoPostal) {
            cambios.codigoPostal = sugerencia.codigoPostal;
            buscarPorCp(sugerencia.codigoPostal);
          }
        }
      }

      if (Object.keys(cambios).length > 0) actualizar(cambios);
    } catch (err) {
      if (err.name !== "AbortError") {
        // Si Geoapify falla, se conserva el pin para captura manual
      }
    }
  };

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">
            Código Postal *
          </label>
          <input
            type="text"
            maxLength={5}
            value={form.codigoPostal}
            onChange={(e) => {
              const val = e.target.value.replace(/\D/g, "");
              actualizar({ codigoPostal: val });
              if (val.length === 5) buscarPorCp(val);
            }}
            placeholder="Ej. 27000"
            className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
          {cargandoCp && <p className="text-xs text-gray-500 mt-1">Buscando en SEPOMEX...</p>}
        </div>

        <div className="md:col-span-2">
          <label className="block text-sm font-medium text-gray-700 mb-1">
            Colonia / Asentamiento *
          </label>
          {colonias.length > 0 && !cpManual ? (
            <select
              value={form.asentamientoId || ""}
              onChange={(e) => {
                const elegido = colonias.find((c) => String(c.id) === e.target.value);
                if (elegido) {
                  actualizar({
                    asentamientoId: elegido.id,
                    colonia: elegido.asentamiento,
                    municipio: elegido.municipio,
                    estado: elegido.estado,
                  });
                }
              }}
              className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm bg-white"
            >
              {colonias.map((c) => (
                <option key={c.id} value={c.id}>
                  {c.asentamiento} ({c.tipo})
                </option>
              ))}
            </select>
          ) : (
            <input
              type="text"
              value={form.colonia}
              onChange={(e) => actualizar({ colonia: e.target.value, asentamientoId: null })}
              placeholder="Escribe la colonia"
              className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
            />
          )}
        </div>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">Municipio *</label>
          <input
            type="text"
            value={form.municipio}
            onChange={(e) => actualizar({ municipio: e.target.value })}
            className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
        </div>
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">Estado *</label>
          <input
            type="text"
            value={form.estado}
            onChange={(e) => actualizar({ estado: e.target.value })}
            className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
        </div>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="md:col-span-2">
          <label className="block text-sm font-medium text-gray-700 mb-1">Calle *</label>
          <input
            type="text"
            value={form.calle}
            onChange={(e) => {
              setEditadosManual((p) => ({ ...p, calle: true }));
              actualizar({ calle: e.target.value });
            }}
            placeholder="Av. Morelos"
            className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
        </div>
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">Núm. Exterior *</label>
          <input
            type="text"
            value={form.numeroExterior}
            onChange={(e) => {
              setEditadosManual((p) => ({ ...p, numeroExterior: true }));
              actualizar({ numeroExterior: e.target.value });
            }}
            placeholder="123"
            className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
        </div>
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">Núm. Interior</label>
          <input
            type="text"
            value={form.numeroInterior}
            onChange={(e) => actualizar({ numeroInterior: e.target.value })}
            placeholder="Local 4"
            className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
        </div>
      </div>

      <div>
        <label className="block text-sm font-medium text-gray-700 mb-1">
          Referencias (entre calles, fachada, etc.)
        </label>
        <input
          type="text"
          value={form.referencias}
          onChange={(e) => actualizar({ referencias: e.target.value })}
          placeholder="Frente a la plaza principal"
          className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
        />
      </div>

      <div>
        <div className="flex items-center justify-between mb-1">
          <label className="block text-sm font-medium text-gray-700">
            Ubicación exacta en el mapa (haz clic o arrastra el pin) *
          </label>
          {form.latitud && form.longitud && (
            <span className="text-xs text-green-700 font-medium">
              Pin confirmado: {form.latitud}, {form.longitud}
            </span>
          )}
        </div>

        {avisoCp && (
          <p className="text-xs text-amber-700 bg-amber-50 border border-amber-200 rounded p-2 mb-2">
            {avisoCp}
          </p>
        )}

        <MapaLeaflet
          latitud={form.latitud}
          longitud={form.longitud}
          onSeleccionarPunto={manejarPinMapa}
        />
      </div>
    </div>
  );
}