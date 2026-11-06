import Stripe from "stripe";

// Cliente de Stripe para usar SOLO en el servidor (rutas /api y componentes de servidor).
// Regla del MVP (REQ-15): la pasarela funciona unicamente en modo de prueba.
export function getStripe() {
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) {
    throw new Error("Falta STRIPE_SECRET_KEY en las variables de entorno");
  }
  if (!key.startsWith("sk_test_") && !key.startsWith("rk_test_")) {
    throw new Error("Solo se permiten llaves de prueba de Stripe (sk_test_). El MVP no procesa pagos reales.");
  }
  return new Stripe(key);
}
