"use client";
import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import Sidebar from "../../components/Sidebar";
import { supabase } from "../../lib/supabase";

// Protege el dashboard: sin sesion de Supabase se redirige a /login.
// Nota: esta revision es de interfaz. La proteccion real de los datos depende de las politicas RLS en Supabase.
export default function DashboardLayout({ children }) {
  const router = useRouter();
  const [listo, setListo] = useState(false);

  useEffect(() => {
    let activo = true;
    supabase.auth.getSession().then(({ data }) => {
      if (!activo) return;
      if (!data.session) router.replace("/login");
      else setListo(true);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((_evento, session) => {
      if (!session) router.replace("/login");
    });
    return () => {
      activo = false;
      sub.subscription.unsubscribe();
    };
  }, [router]);

  if (!listo) return null;

  return (
    <div className="flex">
      <Sidebar />
      <section className="flex-1 p-8">{children}</section>
    </div>
  );
}
