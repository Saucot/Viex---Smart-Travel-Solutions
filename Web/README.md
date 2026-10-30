# VIEX B2B – Portal web para comercios (Next.js + Tailwind)

## Cómo correrlo
1. Instalar Node.js 18 o superior.
2. En esta carpeta: `npm install`
3. Copiar `.env.local.example` a `.env.local` y poner la URL y la anon key de Supabase.
4. `npm run dev` y abrir http://localhost:3000

## Estructura
- app/login: inicio de sesión con Supabase Auth
- app/dashboard: resumen, cupones y perfil del negocio
- components/Sidebar.js: menú lateral
- lib/supabase.js: cliente de Supabase

Los datos del dashboard y los cupones son de ejemplo; la conexión real a la base de datos va en el Sprint 7.
