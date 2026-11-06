// Lee los parametros de la URL de la pagina de pagos.
// En Next.js 15 y 16 el valor llega como una promesa, por eso se espera con await.
export async function leerParametrosPago(parametros) {
  const params = await parametros;
  const sessionId = typeof params?.session_id === "string" ? params.session_id : undefined;
  const cancelado = params?.estado === "cancelado";
  return { sessionId, cancelado };
}
