# Guía: Stripe (modo de prueba) y despliegue en Vercel

Portal B2B de VIEX · carpeta `Web/` del repositorio · REQ-15 (Stripe en Test Mode) y REQ-9 (Vercel)

## 1. Requisitos
- Node.js 20.9 o más nuevo.
- Dependencias del proyecto: Next.js 16.4.3, React 19 y el paquete `stripe`. Para instalarlas desde cero basta con:

```bash
cd Web
npm install
npm audit
npm run build
```

Copia `.env.local.example` a `.env.local` y llena los valores. Ese archivo NO se sube a GitHub.

## 2. Cómo funcionan los pagos
- Todos los pagos de VIEX son **con tarjeta** (tarjeta virtual). El código fija `payment_method_types: ["card"]`.
- El portal solo conecta al viajero con el comercio; en esta versión el pago es una simulación en Test Mode.
- El servidor rechaza llaves que no sean de prueba (`sk_test_`) y webhooks de modo real.
- Crear un pago exige una sesión de Supabase válida. El navegador manda su token y el servidor lo verifica.
- El aviso de "pago confirmado" aparece solo después de que el servidor confirma el pago con Stripe y comprueba que la sesión de pago pertenece al usuario.
- El historial de pagos está deshabilitado hasta que los pagos se guarden por comercio en Supabase.

## 3. Probar en local
1. En Developers → API keys de Stripe (modo de prueba) copia la Secret key (`sk_test_`) a `STRIPE_SECRET_KEY`.
2. Llena también `NEXT_PUBLIC_SUPABASE_URL` y `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
3. Corre `npm run dev` y entra a `http://localhost:3000` con un usuario de prueba de Supabase.
4. Abre **Pagos (prueba)**, pon un concepto y un monto, y paga con `4242 4242 4242 4242`, cualquier fecha futura y cualquier CVC.
5. Al volver al portal debe aparecer el aviso verde de confirmación.

### Webhook en local (opcional)
```bash
stripe listen --forward-to localhost:3000/api/stripe/webhook
```
Copia el `whsec_...` a `STRIPE_WEBHOOK_SECRET`. Al pagar, la terminal de `npm run dev` imprime "Pago de prueba completado".

## 4. Vercel (Preview y Producción)
1. Importa el repositorio en vercel.com (Add New → Project).
2. En **Root Directory** elige `Web`.
3. En **Environment Variables** agrega `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `STRIPE_SECRET_KEY` (`sk_test_`) y `STRIPE_WEBHOOK_SECRET`.
4. No definas `NEXT_PUBLIC_SITE_URL` en Preview: sin ella el portal usa la URL de cada despliegue. Defínela solo en Producción.
5. Cada Pull Request genera un despliegue **Preview**. Revísalo antes del merge y comparte su enlace en el PR.
6. En Stripe (modo de prueba) → Developers → Webhooks → Add endpoint:
   - URL: `https://TU-DESPLIEGUE.vercel.app/api/stripe/webhook`
   - Evento: `checkout.session.completed`
   - Copia el *Signing secret* (`whsec_...`) a `STRIPE_WEBHOOK_SECRET` en Vercel y haz Redeploy.
7. En Supabase → Authentication → URL Configuration, agrega la URL de Vercel como *Site URL*.

Nota: el plan Hobby de Vercel no permite uso comercial. Para el MVP académico no hay problema.

## 5. Evidencia para el cierre del sprint
- Stripe en modo de prueba y el pago de prueba completado.
- El aviso verde "Pago de prueba confirmado por Stripe".
- Vercel con el despliegue Preview en *Ready* y su URL.
- Environment Variables en Vercel, con los valores ocultos.
- El webhook en Stripe con entrega exitosa (200).
- Entrar a `/dashboard` sin sesión y que redirija a `/login`.
