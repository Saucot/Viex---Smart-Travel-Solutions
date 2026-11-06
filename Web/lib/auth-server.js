import { createClient } from "@supabase/supabase-js";

// Verifica EN EL SERVIDOR quien hace la peticion.
// El navegador manda su token de Supabase en la cabecera "Authorization: Bearer <token>"
// y aqui se valida con Supabase. Devuelve el usuario o null.
export async function usuarioDesdeRequest(req) {
  const cabecera = req.headers.get("authorization") || "";
  const token = cabecera.startsWith("Bearer ") ? cabecera.slice(7).trim() : "";
  if (!token) return null;

  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) return null;

  const cliente = createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await cliente.auth.getUser(token);
  if (error || !data?.user) return null;
  return data.user;
}
