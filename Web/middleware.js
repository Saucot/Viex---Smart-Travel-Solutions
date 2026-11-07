import { NextResponse } from "next/server";

export function middleware(request) {
  // 1. Buscamos exactamente la cookie que inyectamos en el login
  const token = request.cookies.get("supabase-auth-token");

  // 2. Si el usuario intenta entrar a cualquier ruta de /dashboard y NO tiene la cookie...
  if (request.nextUrl.pathname.startsWith("/dashboard")) {
    if (!token) {
      // Lo rebotamos al login
      return NextResponse.redirect(new URL("/login", request.url));
    }
  }

  // 3. Si tiene la cookie o está en otra ruta (como /login), lo dejamos pasar
  return NextResponse.next();
}

// Le decimos al middleware que SOLO vigile la carpeta del dashboard
export const config = {
  matcher: ["/dashboard/:path*"],
};
