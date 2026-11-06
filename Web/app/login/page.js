"use client";
import { useState } from "react";
import { supabase } from "../../lib/supabase";

export default function Login() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  async function entrar(e) {
    e.preventDefault();
    setError("");
    
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    
    if (error) return setError("Correo o contraseña incorrectos");
    
    // 1. Creamos la cookie que el middleware está buscando ansiosamente
    document.cookie = "supabase-auth-token=activa; path=/; max-age=86400";
    
    // 2. Forzamos la navegación nativa para que el middleware valide la cookie
    window.location.href = "/dashboard";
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
      </form>
    </main>
  );
}