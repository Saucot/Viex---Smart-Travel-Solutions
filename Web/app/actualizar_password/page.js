"use client";
import { useState } from "react";
import { createBrowserClient } from "@supabase/ssr";
import { useRouter } from "next/navigation";

export default function ActualizarPassword() {
  const router = useRouter();
  const [password, setPassword] = useState("");
  const [confirmar, setConfirmar] = useState("");
  const [cargando, setCargando] = useState(false);
  const [mensaje, setMensaje] = useState({ tipo: "", texto: "" });

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  const guardarNuevaPassword = async (e) => {
    e.preventDefault();
    setMensaje({ tipo: "", texto: "" });

    if (password.length < 6) {
      setMensaje({ tipo: "error", texto: "La contraseña debe tener al menos 6 caracteres." });
      return;
    }

    if (password !== confirmar) {
      setMensaje({ tipo: "error", texto: "Las contraseñas no coinciden." });
      return;
    }

    setCargando(true);
    const supabase = getSupabase();

    const { error } = await supabase.auth.updateUser({ password });

    if (error) {
      setMensaje({ tipo: "error", texto: `Error al actualizar: ${error.message}` });
      setCargando(false);
    } else {
      setMensaje({
        tipo: "exito",
        texto: "¡Contraseña actualizada con éxito! Redirigiendo al panel...",
      });
      setTimeout(() => {
        router.push("/dashboard");
      }, 2000);
    }
  };

  return (
    <div className="min-h-screen bg-slate-100 flex items-center justify-center p-4">
      <div className="bg-white rounded-xl shadow-lg p-8 w-full max-w-md border-t-4 border-viex-blue">
        <div className="text-center mb-6">
          <h1 className="text-2xl font-bold text-slate-800">Nueva contraseña</h1>
          <p className="text-sm text-slate-500 mt-1">
            Escribe tu nueva contraseña para recuperar el acceso.
          </p>
        </div>

        <form onSubmit={guardarNuevaPassword} className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">
              Nueva contraseña
            </label>
            <input
              type="password"
              required
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Mínimo 6 caracteres"
              className="w-full border border-slate-300 rounded-lg p-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-viex-blue"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">
              Confirmar contraseña
            </label>
            <input
              type="password"
              required
              value={confirmar}
              onChange={(e) => setConfirmar(e.target.value)}
              placeholder="Repite tu contraseña"
              className="w-full border border-slate-300 rounded-lg p-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-viex-blue"
            />
          </div>

          {mensaje.texto && (
            <div
              className={`p-3 rounded-lg text-sm font-medium ${
                mensaje.tipo === "error"
                  ? "bg-red-100 text-red-700 border border-red-200"
                  : "bg-green-100 text-green-700 border border-green-200"
              }`}
            >
              {mensaje.texto}
            </div>
          )}

          <button
            type="submit"
            disabled={cargando}
            className="w-full bg-viex-blue text-white font-semibold py-2.5 rounded-lg hover:opacity-90 transition disabled:bg-slate-400"
          >
            {cargando ? "Guardando..." : "Guardar nueva contraseña"}
          </button>
        </form>
      </div>
    </div>
  );
}//sa