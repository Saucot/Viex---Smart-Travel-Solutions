import { describe, it, expect, vi, afterEach } from "vitest";
import {
  obtenerConfiguracionTarifaAfiliacion,
  obtenerConfiguracionTransicion,
} from "../lib/afiliacion-config";
import {
  detectarConfirmacionBackend,
  evaluarEstadoAfiliacion,
  evaluarPropiedadComercio,
} from "../lib/afiliacion-estado";
import {
  crearClienteSupabaseAdmin,
  SupabaseAdminConfigError,
} from "../lib/supabase-admin";

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("propiedad comercial (usuario_id vs auth_id)", () => {
  const U1 = "22222222-2222-4222-8222-222222222222";
  const U2 = "33333333-3333-4333-8333-333333333333";

  it("acepta cuando auth_id coincide y usuario_id es nulo", () => {
    const r = evaluarPropiedadComercio({ auth_id: U1, usuario_id: null }, U1);
    expect(r.autorizado).toBe(true);
    expect(r.motivo).toBe("auth_id");
  });

  it("acepta cuando usuario_id coincide y auth_id es nulo", () => {
    const r = evaluarPropiedadComercio({ auth_id: null, usuario_id: U1 }, U1);
    expect(r.autorizado).toBe(true);
    expect(r.motivo).toBe("usuario_id");
  });

  it("acepta cuando ambas columnas coinciden con el mismo usuario", () => {
    const r = evaluarPropiedadComercio({ auth_id: U1, usuario_id: U1 }, U1);
    expect(r.autorizado).toBe(true);
    expect(r.motivo).toBe("ambos");
  });

  it("rechaza cuando auth_id y usuario_id difieren (no asume equivalencia)", () => {
    expect(evaluarPropiedadComercio({ auth_id: U2, usuario_id: U1 }, U1)).toEqual({
      autorizado: false,
      motivo: "conflicto_propiedad",
    });
    expect(evaluarPropiedadComercio({ auth_id: U1, usuario_id: U2 }, U1)).toEqual({
      autorizado: false,
      motivo: "conflicto_propiedad",
    });
  });

  it("rechaza comercios ajenos o sin propietario", () => {
    expect(evaluarPropiedadComercio({ auth_id: null, usuario_id: U2 }, U1).autorizado).toBe(false);
    expect(evaluarPropiedadComercio({ auth_id: U2, usuario_id: null }, U1).autorizado).toBe(false);
    expect(evaluarPropiedadComercio({ auth_id: null, usuario_id: null }, U1).autorizado).toBe(false);
  });
});

describe("configuración de servidor sin tarifas ni fechas inventadas", () => {
  it("no asigna 499 ni 699 por defecto cuando falta VIEX_AFILIACION_MENSUAL_MXN", () => {
    vi.stubEnv("VIEX_AFILIACION_MENSUAL_MXN", "");
    const tarifa = obtenerConfiguracionTarifaAfiliacion();
    expect(tarifa.configurada).toBe(false);
    expect(tarifa.montoMxn).toBeNull();
    expect(tarifa.montoCentavos).toBeNull();
  });

  it("no activa la transición ni inventa una fecha de corte cuando falta VIEX_AFILIACION_TRANSICION_CORTE_UTC", () => {
    vi.stubEnv("VIEX_AFILIACION_TRANSICION_CORTE_UTC", "");
    const transicion = obtenerConfiguracionTransicion();
    expect(transicion.activa).toBe(false);
    expect(transicion.corteIso).toBeNull();
  });

  it("rechaza crear cliente admin si falta SUPABASE_SERVICE_ROLE_KEY aunque exista ANON_KEY", () => {
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "https://example.supabase.co");
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_ANON_KEY", "anon_key_presente");
    vi.stubEnv("SUPABASE_SERVICE_ROLE_KEY", "");

    expect(() => crearClienteSupabaseAdmin()).toThrow(SupabaseAdminConfigError);
  });
});

describe("estado de afiliación y actualización tras confirmación real del backend", () => {
  const ahora = new Date("2026-12-10T12:00:00Z");

  it("clasifica correctamente vigente, vencida y sin acreditar", () => {
    const sinAcreditar = evaluarEstadoAfiliacion(
      { activo: true, afiliacion_inicio_at: null, afiliacion_vigente_hasta: null },
      ahora
    );
    expect(sinAcreditar.codigo).toBe("sin_acreditar");
    expect(sinAcreditar.visibleEnApp).toBe(false);

    const vigente = evaluarEstadoAfiliacion(
      {
        activo: true,
        afiliacion_inicio_at: "2026-12-01T00:00:00Z",
        afiliacion_vigente_hasta: "2027-01-01T00:00:00Z",
      },
      ahora
    );
    expect(vigente.codigo).toBe("vigente");
    expect(vigente.visibleEnApp).toBe(true);

    const vencida = evaluarEstadoAfiliacion(
      {
        activo: true,
        afiliacion_inicio_at: "2026-10-01T00:00:00Z",
        afiliacion_vigente_hasta: "2026-11-01T00:00:00Z",
      },
      ahora
    );
    expect(vencida.codigo).toBe("vencida");
    expect(vencida.vigenteHasta).toBe("2026-11-01T00:00:00.000Z");
    expect(vencida.visibleEnApp).toBe(false);
  });

  it("distingue la suspensión administrativa de la vigencia económica", () => {
    const suspendidoConVigencia = evaluarEstadoAfiliacion(
      {
        activo: false,
        afiliacion_inicio_at: "2026-12-01T00:00:00Z",
        afiliacion_vigente_hasta: "2027-01-01T00:00:00Z",
      },
      ahora
    );
    expect(suspendidoConVigencia.codigo).toBe("vigente");
    expect(suspendidoConVigencia.suspendidoAdministrativamente).toBe(true);
    expect(suspendidoConVigencia.visibleEnApp).toBe(false);
  });

  it("no marca confirmación mientras el backend no actualice Supabase y sí actualiza tras acreditación real", () => {
    const comercioAntes = {
      id: "11111111-1111-4111-8111-111111111111",
      activo: true,
      afiliacion_inicio_at: null,
      afiliacion_vigente_hasta: null,
    };

    // Antes de que el webhook termine: Supabase devuelve el mismo estado
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioAntes,
        comercioActual: { ...comercioAntes },
        historialActual: [],
        paymentIntentId: "pi_test_real_1",
      })
    ).toBe(false);

    // Despues de que el webhook invoca registrar_pago_afiliacion_mensual
    const comercioDespues = {
      ...comercioAntes,
      afiliacion_inicio_at: "2026-12-10T12:01:00Z",
      afiliacion_vigente_hasta: "2027-01-10T12:01:00Z",
    };
    const historialDespues = [
      {
        id: "hist-1",
        comercio_id: comercioAntes.id,
        stripe_session_id: "pi_test_real_1",
        monto: 550,
        estado: "completado",
        periodo_inicio: "2026-12-10T12:01:00Z",
        periodo_fin: "2027-01-10T12:01:00Z",
      },
    ];

    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioAntes,
        comercioActual: comercioDespues,
        historialActual: historialDespues,
        paymentIntentId: "pi_test_real_1",
      })
    ).toBe(true);

    const estadoTrasConfirmacion = evaluarEstadoAfiliacion(comercioDespues, ahora);
    expect(estadoTrasConfirmacion.codigo).toBe("vigente");
    expect(estadoTrasConfirmacion.visibleEnApp).toBe(true);
  });

  it("confirma únicamente con PaymentIntent exacto, comercio correcto, estado completado y periodo válido", () => {
    const COMERCIO_ID = "11111111-1111-4111-8111-111111111111";
    const OTRO_COMERCIO_ID = "99999999-9999-4999-8999-999999999999";

    const comercioVigenteAntes = {
      id: COMERCIO_ID,
      activo: true,
      afiliacion_inicio_at: "2026-12-01T00:00:00Z",
      afiliacion_vigente_hasta: "2027-01-01T00:00:00Z",
    };
    const comercioAvanzado = {
      ...comercioVigenteAntes,
      afiliacion_vigente_hasta: "2027-02-01T00:00:00Z",
    };

    // 1. Afiliacion vigente anterior sin registro del nuevo PaymentIntent
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: { ...comercioVigenteAntes },
        historialActual: [
          {
            id: "hist-previo",
            comercio_id: COMERCIO_ID,
            stripe_session_id: "pi_test_anterior",
            estado: "completado",
            periodo_inicio: "2026-12-01T00:00:00Z",
            periodo_fin: "2027-01-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 2. Sin respaldo indirecto: aunque avance afiliacion_vigente_hasta y haya nuevo periodo sin stripe_session_id coincidente
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-sin-ref",
            comercio_id: COMERCIO_ID,
            stripe_session_id: null,
            estado: "completado",
            periodo_inicio: "2027-01-01T00:00:00Z",
            periodo_fin: "2027-02-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 3. Pago historico sin periodo_inicio/periodo_fin no confirma
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-sin-periodo",
            comercio_id: COMERCIO_ID,
            stripe_session_id: "pi_test_renovacion_nueva",
            estado: "completado",
            periodo_inicio: null,
            periodo_fin: null,
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 4. Periodo invalido (periodo_fin <= periodo_inicio) no confirma
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-periodo-invalido",
            comercio_id: COMERCIO_ID,
            stripe_session_id: "pi_test_renovacion_nueva",
            estado: "completado",
            periodo_inicio: "2027-02-01T00:00:00Z",
            periodo_fin: "2027-01-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 5. Estado distinto de completado no confirma
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-pendiente",
            comercio_id: COMERCIO_ID,
            stripe_session_id: "pi_test_renovacion_nueva",
            estado: "pendiente",
            periodo_inicio: "2027-01-01T00:00:00Z",
            periodo_fin: "2027-02-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 6. Comercio distinto en historial_pagos no confirma
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-otro-comercio",
            comercio_id: OTRO_COMERCIO_ID,
            stripe_session_id: "pi_test_renovacion_nueva",
            estado: "completado",
            periodo_inicio: "2027-01-01T00:00:00Z",
            periodo_fin: "2027-02-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 7. Renovacion diferente (otro pi_) no confirma
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-otro-pi",
            comercio_id: COMERCIO_ID,
            stripe_session_id: "pi_test_otro",
            estado: "completado",
            periodo_inicio: "2027-01-01T00:00:00Z",
            periodo_fin: "2027-02-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(false);

    // 8. Coincidencia exacta (pi_, comercio_id, completado y periodo valido) si confirma
    expect(
      detectarConfirmacionBackend({
        comercioAnterior: comercioVigenteAntes,
        comercioActual: comercioAvanzado,
        historialActual: [
          {
            id: "hist-nuevo",
            comercio_id: COMERCIO_ID,
            stripe_session_id: "pi_test_renovacion_nueva",
            estado: "completado",
            periodo_inicio: "2027-01-01T00:00:00Z",
            periodo_fin: "2027-02-01T00:00:00Z",
          },
        ],
        paymentIntentId: "pi_test_renovacion_nueva",
      })
    ).toBe(true);
  });
});
