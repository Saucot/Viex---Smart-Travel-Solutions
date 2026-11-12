import { describe, it, expect } from 'vitest';
import { leerParametrosPago } from '../lib/pagos-params';

describe('aviso de pago cancelado', () => {
  it('marca cancelado cuando estado=cancelado (la URL que genera el checkout)', () => {
    const resultado = leerParametrosPago({ estado: 'cancelado' });
    expect(resultado.cancelado).toBe(true);
  });
});
