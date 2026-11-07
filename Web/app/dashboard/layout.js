"use client";
import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { supabase } from "../../lib/supabase"; // Revisa que esta ruta apunte a tu archivo supabase
import Sidebar from "../../components/Sidebar"; // Revisa que esta ruta apunte a tu Sidebar

export default function DashboardLayout({ children }) {
  const router = useRouter();
  const [listo, setListo] = useState(false);

  useEffect(() => {
    let activo = true;

    // 1. Verificamos la sesión con paciencia
    supabase.auth.getSession().then(({ data }) => {
      if (!activo) return;
      if (!data.session) {
        router.replace("/login");
      } else {
        setListo(true);
      }
    });

    // 2. EL SECRETO: Le decimos explícitamente que SOLO expulse si cierran sesión manual
    const { data: sub } = supabase.auth.onAuthStateChange((evento, session) => {
      if (evento === "SIGNED_OUT") {
        router.replace("/login");
      }
    });

    return () => {
      activo = false;
      sub.subscription.unsubscribe();
    };
  }, [router]);

  // Si no está listo, se queda en blanco (evita pantallazos raros)
  if (!listo) return null;

  return (
    <div className="flex">
      <Sidebar />
      <section className="flex-1 p-8">{children}</section>
    </div>
  );
}
