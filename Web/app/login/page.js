"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { supabase } from "../../lib/supabase";

// Diagnóstico temporal: muestra a qué servidor de Supabase apunta esta versión (solo el dominio, no es secreto).
const urlSupabase = process.env.NEXT_PUBLIC_SUPABASE_URL || "";
let conexion = "SIN CONFIGURAR";
try {
  conexion = new URL(urlSupabase).host;
} catch {
  conexion = urlSupabase ? "URL INVÁLIDA" : "SIN CONFIGURAR";
}

export default function Login() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  async function entrar(e) {
    e.preventDefault();
    setError("");
    console.log("1. Botón presionado, enviando datos a Supabase...");

    const { data, error } = await supabase.auth.signInWithPassword({ email, password });
    
    if (error) {
      console.error("Error de login:", error);
      return setError("No se pudo iniciar sesión: " + error.message);
    }
    if (!data.session) {
      console.error("Supabase respondió pero sin sesión:", data);
      return setError("Supabase no devolvió una sesión");
    }

    console.log("2. Credenciales correctas. Intentando crear cookie Segura...");
    
    // Guardamos la cookie con los permisos
    document.cookie = `supabase-auth-token=${data.session.access_token}; path=/; max-age=86400; Secure; SameSite=Lax`;
    
    console.log("3. Cookie inyectada. Las cookies legibles actuales son:", document.cookie);
    
    // Le damos 500 milisegundos al navegador para guardarla físicamente antes de que Next.js destruya esta página
    setTimeout(() => {
      console.log("4. Redirigiendo al dashboard...");
      router.push("/dashboard");
    }, 500);
  }

  return (
    <main className="min-h-screen flex items-center justify-center bg-viex-dark">
      <form onSubmit={entrar} className="bg-white p-8 rounded-xl w-full max-w-sm space-y-4">
        <h1 className="text-2xl font-bold text-viex-blue">VIEX Comercios</h1>
        <input className="w-full border rounded p-2" type="email" placeholder="Correo"
          value={email} onChange={(e) => setEmail(e.target.value)} required />
        <input className="w-full border rounded p-2" type="password" placeholder="Contraseña"
          value={password} onChange={(e) => setPassword(e.target.value)} required />
        {error && <p className="text-red-600 text-sm">{error}</p>}
        <button className="w-full bg-viex-blue text-white rounded p-2">Iniciar sesión</button>
        <p className="text-xs text-slate-400">Conexión: {conexion}</p>
      </form>
    </main>
  );
}
