"use client";
import { useState } from "react";
import { createClient } from "../../lib/supabase";

export default function Login() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  
  // Inicializamos el cliente de Supabase dentro del componente
  const supabase = createClient();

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

      // CONGELAMOS EL PROCESO AQUÍ PARA DIAGNOSTICAR
      console.log("1. Sesión real devuelta por Supabase:", data.session);
      console.log("2. Cookies detectadas por el navegador:", document.cookie);
      
      setError("✅ LOGIN EXITOSO. Revisa la consola y la pestaña Application > Cookies ahora mismo.");
      setLoading(false);
      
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
        
        {/* Ahora usaremos el espacio de error para mostrar el mensaje de éxito en verde o errores en rojo */}
        {error && (
          <p className={`text-sm font-medium ${error.includes('✅') ? 'text-green-600' : 'text-red-600'}`}>
            {error}
          </p>
        )}
        
        <button 
          type="submit"
          className="w-full bg-viex-blue text-white rounded p-2 font-semibold disabled:opacity-50"
          disabled={loading}
        >
          {loading ? "Ingresando..." : "Iniciar sesión"}
        </button>
      </form>
    </main>
  );
}