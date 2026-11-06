"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { supabase } from "../../lib/supabase";

export default function Login() {
  const router = useRouter(); // Volvemos a traer el router
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  async function entrar(e) {
    e.preventDefault();
    setError("");
    
    // 1. Iniciamos sesión en Supabase (esto llena la memoria que pide el Layout)
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) return setError("Correo o contraseña incorrectos");
    
    // 2. Creamos la cookie manualmente (esto le abre la puerta al Middleware)
    document.cookie = "supabase-auth-token=activa; path=/; max-age=86400";
    
    // 3. Navegación suave: cambiamos de pantalla sin recargar, 
    // así el Layout reconoce la sesión de inmediato y no hay pantallazo.
    router.push("/dashboard");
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