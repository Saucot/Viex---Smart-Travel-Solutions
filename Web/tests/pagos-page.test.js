import { describe, it, expect } from 'vitest';
import { leerParametrosPago } from '../lib/pagos-params';

describe('leerParametrosPago', () => {
  it('detecta estado de exito correctamente', () => {
    const params = new URLSearchParams('estado=exito&session_id=cs_test_123');
    const resultado = leerParametrosPago(params);

    expect(resultado.estado).toBe('exito');
    expect(resultado.sessionId).toBe('cs_test_123');
    expect(resultado.cancelado).toBe(false);
  });

  it('detecta cancelacion desde parametro canceled', () => {
    const params = { canceled: 'true' };
    const resultado = leerParametrosPago(params);

    expect(resultado.cancelado).toBe(true);
    expect(resultado.estado).toBe('cancelado');
  });

  it('procesa objetos vacios sin explotar', () => {
    const resultado = leerParametrosPago({});
    expect(resultado.estado).toBeNull();
    expect(resultado.cancelado).toBe(false);
    expect(resultado.sessionId).toBeNull();
  });
});
