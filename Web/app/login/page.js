"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "../../lib/supabase"; // Ajusta la ruta a tu lib/supabase si es diferente

export default function LoginPage() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState(null);
  const router = useRouter();
  const supabase = createClient();

  const handleLogin = async (e) => {
    e.preventDefault();
    setError(null);

    const { data, error } = await supabase.auth.signInWithPassword({
      email,
      password,
    });

    if (error) {
      setError(error.message);
      return;
    }

    // 🚀 REDIRECCIÓN AL DASHBOARD AL INICIAR SESIÓN CON ÉXITO
    if (data?.user) {
      router.push("/dashboard");
      router.refresh(); // Refresca la ruta para que los Server Components lean las nuevas cookies
    }
  };

  return (
    <form onSubmit={handleLogin}>
      {/* Tu código HTML/JSX del formulario */}
    </form>
  );
}