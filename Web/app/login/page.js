"use client";
import { useState } from "react";
import { createBrowserClient } from "@supabase/ssr";
import { useRouter } from "next/navigation";

export default function Login() {
  const router = useRouter();
  // Modos posibles: "login" | "registro" | "recuperar"
  const [modo, setModo] = useState("login");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [cargando, setCargando] = useState(false);
  const [mensaje, setMensaje] = useState({ tipo: "", texto: "" });

  const getSupabase = () => {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) return null;
    return createBrowserClient(url, key);
  };

  const cambiarModo = (nuevoModo) => {
    setModo(nuevoModo);
    setMensaje({ tipo: "", texto: "" });
  };

  const manejarSubmit = async (e) => {
    e.preventDefault();
    setCargando(true);
    setMensaje({ tipo: "", texto: "" });

    const supabase = getSupabase();
    if (!supabase) {
      setMensaje({ tipo: "error", texto: "Error de configuración de Supabase." });
      setCargando(false);
      return;
    }

    try {
      if (modo === "login") {
        const { error } = await supabase.auth.signInWithPassword({
          email: email.trim(),
          password,
        });

        if (error) {
          setMensaje({ tipo: "error", texto: "Correo o contraseña incorrectos." });
        } else {
          router.push("/dashboard");
          router.refresh();
        }
      } else if (modo === "registro") {
        if (password.length < 6) {
          setMensaje({ tipo: "error", texto: "La contraseña debe tener al menos 6 caracteres." });
          setCargando(false);
          return;
        }

        const { data, error } = await supabase.auth.signUp({
          email: email.trim(),
          password,
          options: {
            emailRedirectTo: `${window.location.origin}/dashboard`,
          },
        });

        if (error) {
          setMensaje({ tipo: "error", texto: `Error al registrar: ${error.message}` });
        } else if (data?.session) {
          // Si la confirmación por correo está desactivada en Supabase, entra directo
          router.push("/dashboard");
          router.refresh();
        } else {
          setMensaje({
            tipo: "exito",
            texto: "¡Cuenta creada! Revisa tu correo electrónico para confirmar tu cuenta y poder iniciar sesión.",
          });
        }
      } else if (modo === "recuperar") {
        const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), {
          redirectTo: `${window.location.origin}/actualizar-password`,
        });

        if (error) {
          setMensaje({ tipo: "error", texto: `Error: ${error.message}` });
        } else {
          setMensaje({
            tipo: "exito",
            texto: "Te enviamos un correo con el enlace para restablecer tu contraseña. Revisa también tu bandeja de spam.",
          });
        }
      }
    } catch (err) {
      setMensaje({ tipo: "error", texto: "Ocurrió un error inesperado. Intenta de nuevo." });
    }

    setCargando(false);
  };

  return (
    <div className="min-h-screen bg-slate-100 flex items-center justify-center p-4">
      <div className="bg-white rounded-xl shadow-lg p-8 w-full max-w-md border-t-4 border-viex-blue">
        <div className="text-center mb-6">
          <h1 className="text-2xl font-bold text-slate-800">
            {modo === "login" && "Iniciar sesión"}
            {modo === "registro" && "Crear cuenta de negocio"}
            {modo === "recuperar" && "Recuperar contraseña"}
          </h1>
          <p className="text-sm text-slate-500 mt-1">
            {modo === "login" && "Ingresa a tu panel de VIEX"}
            {modo === "registro" && "Registra tu correo para administrar tus cupones"}
            {modo === "recuperar" && "Te enviaremos un enlace a tu correo"}
          </p>
        </div>

        <form onSubmit={manejarSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">
              Correo electrónico
            </label>
            <input
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="ejemplo@negocio.com"
              className="w-full border border-slate-300 rounded-lg p-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-viex-blue"
            />
          </div>

          {modo !== "recuperar" && (
            <div>
              <label className="block text-sm font-medium text-slate-700 mb-1">
                Contraseña
              </label>
              <input
                type="password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••"
                className="w-full border border-slate-300 rounded-lg p-2.5 text-sm focus:outline-none focus:ring-2 focus:ring-viex-blue"
              />
            </div>
          )}

          {modo === "login" && (
            <div className="text-right">
              <button
                type="button"
                onClick={() => cambiarModo("recuperar")}
                className="text-xs font-medium text-viex-blue hover:underline"
              >
                ¿Olvidaste tu contraseña?
              </button>
            </div>
          )}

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
            {cargando
              ? "Procesando..."
              : modo === "login"
              ? "Entrar"
              : modo === "registro"
              ? "Registrarme"
              : "Enviar enlace de recuperación"}
          </button>
        </form>

        <div className="mt-6 pt-4 border-t text-center text-sm text-slate-600">
          {modo === "login" && (
            <p>
              ¿No tienes cuenta?{" "}
              <button
                type="button"
                onClick={() => cambiarModo("registro")}
                className="font-semibold text-viex-blue hover:underline"
              >
                Regístrate aquí
              </button>
            </p>
          )}

          {(modo === "registro" || modo === "recuperar") && (
            <p>
              ¿Ya tienes cuenta?{" "}
              <button
                type="button"
                onClick={() => cambiarModo("login")}
                className="font-semibold text-viex-blue hover:underline"
              >
                Volver a iniciar sesión
              </button>
            </p>
          )}
        </div>
      </div>
    </div>
  );
}