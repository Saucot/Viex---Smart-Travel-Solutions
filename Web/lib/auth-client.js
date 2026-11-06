import { supabase } from "./supabase";

// Token de la sesion actual, para mandarlo a las rutas /api.
export async function tokenActual() {
  const { data } = await supabase.auth.getSession();
  return data.session?.access_token || null;
}
