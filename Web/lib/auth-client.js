"use client";
import { createClient } from "./supabase";

export async function tokenActual() {
  const supabase = createClient();
  const { data: { session } } = await supabase.auth.getSession();
  return session?.access_token || null;
}