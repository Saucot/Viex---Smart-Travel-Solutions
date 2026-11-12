"use client";
import { useRouter } from "next/navigation";
import { createClient } from "../lib/supabase";

export default function LogoutButton() {
  const router = useRouter();
  const supabase = createClient();

  const handleLogout = async () => {
    await supabase.auth.signOut();
    router.push("/login");
  };

  return (
    <button
      onClick={handleLogout}
      className="px-4 py-2 text-sm text-white bg-red-600 rounded hover:bg-red-700 transition-colors"
    >
      Cerrar sesión
    </button>
  );
}