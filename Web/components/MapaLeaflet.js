"use client";

import { useEffect, useRef } from "react";
import L from "leaflet";
import "leaflet/dist/leaflet.css";

// Corregir iconos por defecto de Leaflet en Next.js
delete L.Icon.Default.prototype._getIconUrl;
L.Icon.Default.mergeOptions({
  iconRetinaUrl: "https://unpkg.com/leaflet@1.9.4/dist/images/marker-icon-2x.png",
  iconUrl: "https://unpkg.com/leaflet@1.9.4/dist/images/marker-icon.png",
  shadowUrl: "https://unpkg.com/leaflet@1.9.4/dist/images/marker-shadow.png",
});

export default function MapaLeaflet({ latitud, longitud, onSeleccionarPunto }) {
  const contenedorRef = useRef(null);
  const mapRef = useRef(null);
  const markerRef = useRef(null);

  useEffect(() => {
    if (!contenedorRef.current || mapRef.current) return;

    const centroInicial =
      latitud && longitud ? [latitud, longitud] : [25.5428, -103.4068]; // Torreón

    const map = L.map(contenedorRef.current).setView(centroInicial, latitud ? 16 : 13);

    L.tileLayer(
      `https://maps.geoapify.com/v1/tile/osm-carto/{z}/{x}/{y}.png?apiKey=${process.env.NEXT_PUBLIC_GEOAPIFY_MAP_KEY}`,
      {
        attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors | Powered by <a href="https://www.geoapify.com/">Geoapify</a>',
        maxZoom: 20,
      }
    ).addTo(map);

    const colocarPin = (latlng) => {
      if (!markerRef.current) {
        markerRef.current = L.marker(latlng, { draggable: true }).addTo(map);
        markerRef.current.on("dragend", () => {
          const pos = markerRef.current.getLatLng();
          onSeleccionarPunto(Number(pos.lat.toFixed(6)), Number(pos.lng.toFixed(6)));
        });
      } else {
        markerRef.current.setLatLng(latlng);
      }
      onSeleccionarPunto(Number(latlng.lat.toFixed(6)), Number(latlng.lng.toFixed(6)));
    };

    if (latitud && longitud) {
      markerRef.current = L.marker([latitud, longitud], { draggable: true }).addTo(map);
      markerRef.current.on("dragend", () => {
        const pos = markerRef.current.getLatLng();
        onSeleccionarPunto(Number(pos.lat.toFixed(6)), Number(pos.lng.toFixed(6)));
      });
    }

    map.on("click", (e) => colocarPin(e.latlng));
    mapRef.current = map;

    return () => {
      map.remove();
      mapRef.current = null;
      markerRef.current = null;
    };
  }, []);

  // Mover el pin si cambian las coordenadas desde afuera (ej. al cargar un comercio existente)
  useEffect(() => {
    if (!mapRef.current || !latitud || !longitud) return;
    const latlng = [latitud, longitud];
    if (!markerRef.current) {
      markerRef.current = L.marker(latlng, { draggable: true }).addTo(mapRef.current);
      markerRef.current.on("dragend", () => {
        const pos = markerRef.current.getLatLng();
        onSeleccionarPunto(Number(pos.lat.toFixed(6)), Number(pos.lng.toFixed(6)));
      });
    } else {
      markerRef.current.setLatLng(latlng);
    }
    mapRef.current.setView(latlng, 16);
  }, [latitud, longitud]);

  return (
    <div
      ref={contenedorRef}
      className="w-full h-80 rounded-lg border border-gray-300 z-0"
    />
  );
}