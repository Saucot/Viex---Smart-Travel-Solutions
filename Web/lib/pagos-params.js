export function leerParametrosPago(searchParams = {}) {
  const getParam = (key) => {
    if (!searchParams) return null;
    if (typeof searchParams.get === 'function') {
      return searchParams.get(key);
    }
    return searchParams[key] || null;
  };

  const estado = getParam('estado') || getParam('status');
  const cancelado = estado === 'cancelado' || getParam('canceled') === 'true' || getParam('cancelado') === 'true';
  const sessionId = getParam('session_id') || getParam('sessionId');
  const error = getParam('error');

  return {
    estado: estado || (cancelado ? 'cancelado' : null),
    cancelado,
    sessionId,
    error,
  };
}
