# Guía: Stripe (modo de prueba) y despliegue en Vercel

Portal B2B de VIEX · REQ-15 (Stripe en modo de prueba) y REQ-9 (despliegue en Vercel)

## 1. Antes de correr el proyecto

```bash
npm install stripe          # agrega el paquete de Stripe
npm install next@14         # sube Next.js a la ultima 14.x (la 14.2.5 esta marcada con vulnerabilidad)
npm audit                   # revisa que bajen las vulnerabilidades. No uses "npm audit fix --force" sin revisar
```

Copia `.env.local.example` a `.env.local` y llena los valores (ese archivo NO se sube a GitHub).

## 2. Stripe en modo de prueba

1. Crea una cuenta en stripe.com (gratis) y entra al **modo de prueba** (o a un sandbox).
2. En Developers → API keys copia la **Secret key** (empieza con `sk_test_`) a `STRIPE_SECRET_KEY`.
   El código rechaza cualquier llave que no sea de prueba.
3. Corre `npm run dev`, inicia sesión y entra a **Pagos (prueba)**.
4. Pon un concepto y un monto, pulsa **Pagar (modo de prueba)** y paga con la tarjeta
   `4242 4242 4242 4242`, cualquier fecha futura y cualquier CVC.
5. Al volver al portal verás el aviso verde y el pago en "Últimos pagos de prueba".

### Webhook en local (opcional)
Con el Stripe CLI instalado:
```bash
stripe listen --forward-to localhost:3000/api/stripe/webhook
```
Copia el `whsec_...` que muestra a `STRIPE_WEBHOOK_SECRET`. Al pagar, la terminal de `npm run dev`
imprime "Pago de prueba completado".

## 3. Despliegue en Vercel

1. Sube el proyecto a GitHub (repositorio privado). Revisa que `.env.local` no aparezca en `git status`.
2. En vercel.com → Add New → Project → importa el repositorio.
3. Si el repositorio tiene varias carpetas (Mobile, Backend, etc.), en **Root Directory** elige la carpeta del portal (`viex-b2b`).
4. En **Environment Variables** agrega:
   - `NEXT_PUBLIC_SUPABASE_URL`
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY`
   - `STRIPE_SECRET_KEY` (la `sk_test_`)
   - `STRIPE_WEBHOOK_SECRET` (se llena en el paso 6)
   - `NEXT_PUBLIC_SITE_URL` (la URL que te dé Vercel, por ejemplo `https://viex-b2b.vercel.app`)
5. Pulsa **Deploy** y espera el estado *Ready*.
6. En Stripe (modo de prueba) → Developers → Webhooks → Add endpoint:
   - URL: `https://TU-PROYECTO.vercel.app/api/stripe/webhook`
   - Evento: `checkout.session.completed`
   - Copia el *Signing secret* (`whsec_...`) a `STRIPE_WEBHOOK_SECRET` en Vercel y haz **Redeploy**.
7. En Supabase → Authentication → URL Configuration, agrega la URL de Vercel como *Site URL*.

Nota: el plan Hobby de Vercel no permite uso comercial. Para el MVP académico no hay problema; con comercios reales habría que pasar a Pro.

## 4. Evidencia para el cierre del sprint

- Stripe en modo de prueba (se ve la etiqueta de prueba o sandbox) y la lista de pagos.
- La página de pago de Stripe con la tarjeta 4242 y el aviso verde al volver.
- La sección "Últimos pagos de prueba" con al menos un pago.
- Vercel con el despliegue en *Ready* y la URL pública.
- La pantalla de Environment Variables en Vercel, con los valores ocultos.
- El webhook en Stripe con la entrega exitosa (200).
- Entrar a `/dashboard` sin sesión y que redirija a `/login`.
