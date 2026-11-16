"use client";
import { useState } from "react";
// Asegúrate de que esta importación coincida con cómo usan Supabase en el proyecto
import { createClientComponentClient } from "@supabase/auth-helpers-nextjs";

export default function Perfil() {
  const supabase = createClientComponentClient();
  
  const [formulario, setFormulario] = useState({
    nombre: "",
    giro: "",
    direccion: ""
  });
  
  const [cargando, setCargando] = useState(false);
  const [mensaje, setMensaje] = useState("");

  const manejarCambio = (e) => {
    setFormulario({ ...formulario, [e.target.name]: e.target.value });
  };

  const guardar = async (e) => {
    e.preventDefault();
    setCargando(true);
    setMensaje("");

    if (!formulario.nombre || !formulario.direccion) {
      setMensaje("El nombre y la dirección son obligatorios.");
      setCargando(false);
      return;
    }

    /* 
      NOTA PARA SAÚL: 
      Asegúrate de que 'negocios' sea el nombre correcto de la tabla en Supabase
      y que las columnas se llamen 'nombre', 'giro' y 'direccion'.
    */
    const { error } = await supabase
      .from('negocios') 
      .insert([
        { 
          nombre: formulario.nombre, 
          giro: formulario.giro, 
          direccion: formulario.direccion 
        }
      ]);

    if (error) {
      setMensaje("Error al guardar: " + error.message);
    } else {
      setMensaje("¡Datos guardados correctamente!");
      // Limpiar formulario tras guardar exitosamente
      setFormulario({ nombre: "", giro: "", direccion: "" });
    }
    
    setCargando(false);
  };

  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Perfil del negocio</h1>
      <form onSubmit={guardar} className="bg-white rounded-xl shadow p-6 space-y-4 max-w-lg">
        <input 
          name="nombre"
          value={formulario.nombre}
          onChange={manejarCambio}
          className="w-full border rounded p-2" 
          placeholder="Nombre del negocio" 
        />
        <input 
          name="giro"
          value={formulario.giro}
          onChange={manejarCambio}
          className="w-full border rounded p-2" 
          placeholder="Giro (restaurante, hotel, artesanías)" 
        />
        <input 
          name="direccion"
          value={formulario.direccion}
          onChange={manejarCambio}
          className="w-full border rounded p-2" 
          placeholder="Dirección" 
        />
        
        {/* Mensaje de retroalimentación para el usuario */}
        {mensaje && (
          <p className={`text-sm font-medium ${mensaje.includes('Error') ? 'text-red-500' : 'text-green-600'}`}>
            {mensaje}
          </p>
        )}
        
        <button 
          type="submit"
          disabled={cargando}
          className="bg-viex-blue text-white rounded px-4 py-2 w-full disabled:bg-gray-400"
        >
          {cargando ? "Guardando..." : "Guardar"}
        </button>
      </form>
    </>
  );
}s