"use client";
import { useRouter } from "next/navigation";
import { supabase } from "../lib/supabase";

export default function LogoutButton() {
  const router = useRouter();
  async function salir() {
    await supabase.auth.signOut();
    router.replace("/login");
  }
  return (
    <button onClick={salir} className="mt-8 w-full text-left rounded px-3 py-2 text-slate-300 hover:bg-viex-blue">
      Cerrar sesión
    </button>
  );
}
