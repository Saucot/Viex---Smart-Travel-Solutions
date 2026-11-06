import { NextResponse } from "next/server";

export function middleware(req) {
  // Buscamos cualquier cookie de autenticación generada por Supabase
  const tieneSesion = req.cookies.getAll().some(cookie => 
    cookie.name.includes("supabase-auth-token") || 
    (cookie.name.startsWith("sb-") && cookie.name.endsWith("-auth-token"))
  );

  // Si intenta acceder a una ruta protegida sin sesión, se redirige al Login
  if (req.nextUrl.pathname.startsWith("/dashboard") && !tieneSesion) {
    return NextResponse.redirect(new URL("/", req.url));
  }

  return NextResponse.next();
}

// Configuración estricta para proteger todo lo que esté dentro de dashboard
export const config = {
  matcher: ["/dashboard/:path*"],
};
