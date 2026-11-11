"use client";
import { useState } from "react";
import { supabase } from "../../lib/supabase";

// Diagnóstico temporal: muestra a qué servidor de Supabase apunta esta versión.
const urlSupabase = process.env.NEXT_PUBLIC_SUPABASE_URL || "";
let conexion = "SIN CONFIGURAR";
try {
  conexion = new URL(urlSupabase).host;
} catch {
  conexion = urlSupabase ? "URL INVÁLIDA" : "SIN CONFIGURAR";
}

export default function Login() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  async function entrar(e) {
    e.preventDefault();
    setError("");
    setLoading(true);

    try {
      const { data, error } = await supabase.auth.signInWithPassword({
        email,
        password,
      });

      if (error) {
        setLoading(false);
        return setError("No se pudo iniciar sesión: " + error.message);
      }

      if (!data.session) {
        setLoading(false);
        return setError("Supabase no devolvió una sesión activa.");
      }

      // Redirección completa para forzar el envío de cookies al Middleware de Next.js
      window.location.href = "/dashboard";
    } catch (err) {
      setLoading(false);
      setError("Ocurrió un error inesperado al intentar ingresar.");
    }
  }

  return (
    <main className="min-h-screen flex items-center justify-center bg-viex-dark">
      <form onSubmit={entrar} className="bg-white p-8 rounded-xl w-full max-w-sm space-y-4">
        <h1 className="text-2xl font-bold text-viex-blue">VIEX Comercios</h1>
        
        <input 
          className="w-full border rounded p-2 text-black" 
          type="email" 
          placeholder="Correo"
          value={email} 
          onChange={(e) => setEmail(e.target.value)} 
          required 
          disabled={loading}
        />
        
        <input 
          className="w-full border rounded p-2 text-black" 
          type="password" 
          placeholder="Contraseña"
          value={password} 
          onChange={(e) => setPassword(e.target.value)} 
          required 
          disabled={loading}
        />
        
        {error && <p className="text-red-600 text-sm">{error}</p>}
        
        <button 
          type="submit"
          className="w-full bg-viex-blue text-white rounded p-2 font-semibold disabled:opacity-50"
          disabled={loading}
        >
          {loading ? "Ingresando..." : "Iniciar sesión"}
        </button>
        
        <p className="text-xs text-slate-400 text-center">Conexión: {conexion}</p>
      </form>
    </main>
  );
} 