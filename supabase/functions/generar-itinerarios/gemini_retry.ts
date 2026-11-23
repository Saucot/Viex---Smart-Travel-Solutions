/** Tres intentos como máximo ante un 503, dentro de un plazo común de 90 s. */
export async function fetchGeminiWithRetry(
  url: string,
  options: RequestInit,
  fetchRequest: typeof fetch = fetch,
  wait: (milliseconds: number) => Promise<void> = (milliseconds) =>
    new Promise((resolve) => setTimeout(resolve, milliseconds)),
): Promise<Response> {
  const signal = AbortSignal.timeout(90_000);

  for (let attempt = 0; attempt < 3; attempt++) {
    signal.throwIfAborted();
    const response = await fetchRequest(url, { ...options, signal });

    if (response.status !== 503 || attempt === 2) {
      return response;
    }

    // Libera el cuerpo del intento descartado antes de abrir otra conexión.
    await response.body?.cancel();
    const delay = 2_000 * 2 ** attempt + Math.floor(Math.random() * 500);
    await wait(delay);
  }

  throw new Error("Se agotaron los intentos de consulta a Gemini");
}
