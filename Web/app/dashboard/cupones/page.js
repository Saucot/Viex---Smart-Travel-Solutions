"use client";
import { useState } from "react";

export default function Cupones() {
  const [cupones, setCupones] = useState([
    { id: 1, titulo: "10% en tu consumo", activo: true },
    { id: 2, titulo: "Postre gratis", activo: false },
  ]);
  const [titulo, setTitulo] = useState("");

  function crear(e) {
    e.preventDefault();
    if (!titulo.trim()) return;
    setCupones([...cupones, { id: Date.now(), titulo, activo: true }]);
    setTitulo("");
  }

  function alternar(id) {
    setCupones(cupones.map((c) => (c.id === id ? { ...c, activo: !c.activo } : c)));
  }

  function borrar(id) {
    const confirmar = window.confirm("¿Estás seguro de que deseas eliminar este cupón?");
    if (confirmar) {
      setCupones(cupones.filter((c) => c.id !== id));
    }
  }

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Cupones y ofertas</h1>
      <form onSubmit={crear} className="flex gap-2 mb-6">
        <input className="border rounded p-2 flex-1" placeholder="Nuevo cupón"
          value={titulo} onChange={(e) => setTitulo(e.target.value)} />
        <button className="bg-viex-blue text-white rounded px-4">Crear</button>
      </form>
      <ul className="space-y-2">
        {cupones.map((c) => (
          <li key={c.id} className="bg-white rounded shadow p-4 flex justify-between items-center">
            <span>{c.titulo}</span>
            <div className="flex gap-4">
              <button onClick={() => alternar(c.id)}
                className={c.activo ? "text-green-600 font-medium" : "text-slate-400 font-medium"}>
                {c.activo ? "Activo" : "Inactivo"}
              </button>
              <button onClick={() => borrar(c.id)}
                className="text-red-500 hover:text-red-700 font-medium">
                Borrar
              </button>
            </div>
          </li>
        ))}
      </ul>
    </>
  );
} 