import { describe, it, expect, vi } from "vitest";
import fs from "node:fs";
import path from "node:path";
import {
  ERRORES_CANJE,
  alternarEstadoAcertijoComercio,
  alternarEstadoCuponComercio,
  borrarCuponComercio,
  canjearCuponIndividual,
  cargarComerciosUsuarioCupones,
  cargarDatosCuponesComercio,
  cargarEstadisticasComercio,
  clasificarErrorCanje,
  crearAcertijoComercio,
  crearCoordinadorCanje,
  crearCuponComercio,
  detectarSoporteLectorQr,
  evaluarPropiedadComercioCupones,
  filtrarComerciosPropiosCupones,
  normalizarEstadisticasCupones,
  validarTokenCanje,
} from "../lib/cupones-canje";

const USER_ID = "11111111-1111-4111-8111-111111111111";
const OTRO_USER_ID = "22222222-2222-4222-8222-222222222222";
const COMERCIO_ID = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const COMERCIO_AJENO_ID = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const TOKEN_CANJE_VALIDO = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
const CANJE_ID_VALIDO = "dddddddd-dddd-4ddd-8ddd-dddddddddddd";
const CUPON_ID = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
const ACERTIJO_ID = "ffffffff-ffff-4fff-8fff-ffffffffffff";

const COMERCIO_PROPIO = {
  id: COMERCIO_ID,
  nombre: "Café Central Torreón",
  activo: true,
  usuario_id: USER_ID,
  auth_id: USER_ID,
};

const COMERCIO_SOLO_USUARIO_ID = {
  id: COMERCIO_ID,
  nombre: "Sucursal Norte",
  activo: true,
  usuario_id: USER_ID,
  auth_id: null,
};

const COMERCIO_CONFLICTO = {
  id: COMERCIO_ID,
  nombre: "Comercio con conflicto",
  activo: true,
  usuario_id: USER_ID,
  auth_id: OTRO_USER_ID,
};

const COMERCIO_AJENO = {
  id: COMERCIO_AJENO_ID,
  nombre: "Comercio Ajeno",
  activo: true,
  usuario_id: OTRO_USER_ID,
  auth_id: OTRO_USER_ID,
};

function crearMockSupabase({
  user = { id: USER_ID, email: "comercio@viex.mx" },
  authError = null,
  authReject = null,
  comerciosResult = { data: [COMERCIO_PROPIO], error: null },
  cuponesListResult = { data: [], error: null },
  acertijosListResult = { data: [], error: null },
  insertCuponResult = { data: null, error: null },
  updateCuponResult = { data: null, error: null },
  deleteCuponResult = { data: { id: CUPON_ID }, error: null },
  insertAcertijoResult = { data: null, error: null },
  updateAcertijoResult = { data: null, error: null },
  rpcCanjeHandler = null,
  rpcStatsHandler = null,
} = {}) {
  const registros = {
    rpcCalls: [],
    insertPayloads: [],
    updatePayloads: [],
    eqCalls: [],
    comerciosOrCalls: [],
    tablas: [],
  };

  const construirBuilderComercios = () => {
    const builder = {
      select: vi.fn(() => builder),
      or: vi.fn((expr) => {
        registros.comerciosOrCalls.push(expr);
        return builder;
      }),
      order: vi.fn(async () => comerciosResult),
    };
    return builder;
  };

  const construirBuilderTabla = (tabla) => {
    let modo = "select";
    const builder = {
      select: vi.fn(() => builder),
      insert: vi.fn((rows) => {
        modo = "insert";
        registros.insertPayloads.push({ tabla, rows });
        return builder;
      }),
      update: vi.fn((changes) => {
        modo = "update";
        registros.updatePayloads.push({ tabla, changes });
        return builder;
      }),
      delete: vi.fn(() => {
        modo = "delete";
        return builder;
      }),
      eq: vi.fn((col, val) => {
        registros.eqCalls.push({ tabla, col, val });
        return builder;
      }),
      order: vi.fn(async () =>
        tabla === "cupones" ? cuponesListResult : acertijosListResult
      ),
      single: vi.fn(async () => {
        if (tabla === "cupones") return insertCuponResult;
        return insertAcertijoResult;
      }),
      maybeSingle: vi.fn(async () => {
        if (tabla === "cupones") {
          return modo === "delete" ? deleteCuponResult : updateCuponResult;
        }
        return updateAcertijoResult;
      }),
    };
    return builder;
  };

  const supabase = {
    auth: {
      getUser: vi.fn(async () => {
        if (authReject) throw authReject;
        return { data: { user }, error: authError };
      }),
    },
    from: vi.fn((tabla) => {
      registros.tablas.push(tabla);
      if (tabla === "comercios") return construirBuilderComercios();
      if (tabla === "cupones" || tabla === "acertijos") {
        return construirBuilderTabla(tabla);
      }
      throw new Error(`Tabla no permitida en pruebas de canje: ${tabla}`);
    }),
    rpc: vi.fn(async (nombre, params) => {
      registros.rpcCalls.push({ nombre, params });
      if (nombre === "canjear_cupon") {
        if (rpcCanjeHandler) return rpcCanjeHandler(params);
        return { data: CANJE_ID_VALIDO, error: null };
      }
      if (nombre === "estadisticas_cupones_comercio") {
        if (rpcStatsHandler) return rpcStatsHandler(params);
        return {
          data: [{ cupon_id: CUPON_ID, total_obtenidos: 5, total_canjeados: 2 }],
          error: null,
        };
      }
      throw new Error(`RPC inesperada: ${nombre}`);
    }),
  };

  return { supabase, registros };
}

describe("1. Lectura y validación de UUID individual", () => {
  it("acepta UUID válido y recorta espacios alrededor", () => {
    const res = validarTokenCanje(`  ${TOKEN_CANJE_VALIDO.toUpperCase()}  `);
    expect(res.valido).toBe(true);
    expect(res.token).toBe(TOKEN_CANJE_VALIDO.toUpperCase());
  });

  it("rechaza cadena vacía o con formato distinto a UUID sin llamar al backend", () => {
    expect(validarTokenCanje("")).toMatchObject({
      valido: false,
      codigo: "token_vacio",
    });
    expect(validarTokenCanje("   ")).toMatchObject({
      valido: false,
      codigo: "token_vacio",
    });
    expect(validarTokenCanje("no-es-uuid")).toMatchObject({
      valido: false,
      codigo: "formato_invalido",
    });
    expect(validarTokenCanje(null).valido).toBe(false);
  });

  it("distingue y rechaza explícitamente el codigo_qr promocional general (VIEX-...)", () => {
    const res = validarTokenCanje("VIEX-123456-789");
    expect(res.valido).toBe(false);
    expect(res.codigo).toBe("codigo_promocional");
    expect(res.mensaje).toContain("codigo_qr");
  });

  it("detecta soporte del lector QR por cámara y degrada limpiamente cuando no existe", async () => {
    const sinCamara = await detectarSoporteLectorQr({ win: {}, nav: {} });
    expect(sinCamara.disponible).toBe(false);
    expect(sinCamara.motivo).toBe("sin_camara");

    const sinDetector = await detectarSoporteLectorQr({
      win: {},
      nav: { mediaDevices: { getUserMedia: vi.fn() } },
    });
    expect(sinDetector.disponible).toBe(false);
    expect(sinDetector.motivo).toBe("sin_barcode_detector");

    const sinQr = await detectarSoporteLectorQr({
      win: {
        BarcodeDetector: Object.assign(function FakeDetector() {}, {
          getSupportedFormats: async () => ["ean_13"],
        }),
      },
      nav: { mediaDevices: { getUserMedia: vi.fn() } },
    });
    expect(sinQr.disponible).toBe(false);
    expect(sinQr.motivo).toBe("sin_qr_code");

    const compatible = await detectarSoporteLectorQr({
      win: {
        BarcodeDetector: Object.assign(function FakeDetector() {}, {
          getSupportedFormats: async () => ["qr_code", "aztec"],
        }),
      },
      nav: { mediaDevices: { getUserMedia: vi.fn() } },
    });
    expect(compatible).toEqual({ disponible: true });
  });
});

describe("2. Canje exitoso", () => {
  it("invoca canjear_cupon con p_token_canje y p_comercio_id, valida el UUID retornado y actualiza estadísticas", async () => {
    const { supabase, registros } = crearMockSupabase({
      rpcStatsHandler: () => ({
        data: [{ cupon_id: CUPON_ID, total_obtenidos: 12, total_canjeados: 4 }],
        error: null,
      }),
    });

    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: ` ${TOKEN_CANJE_VALIDO} `,
    });

    expect(res.ok).toBe(true);
    expect(res.canjeId).toBe(CANJE_ID_VALIDO);
    expect(res.estadisticasActualizadas).toBe(true);
    expect(res.estadisticas).toEqual({
      [CUPON_ID]: { obtenidos: 12, canjeados: 4 },
    });
    expect(registros.rpcCalls).toEqual([
      {
        nombre: "canjear_cupon",
        params: {
          p_token_canje: TOKEN_CANJE_VALIDO,
          p_comercio_id: COMERCIO_ID,
        },
      },
      {
        nombre: "estadisticas_cupones_comercio",
        params: { p_comercio_id: COMERCIO_ID },
      },
    ]);
  });

  it("conserva el éxito del canje aunque falle el refresco posterior de estadísticas", async () => {
    const { supabase } = crearMockSupabase({
      rpcStatsHandler: () => ({
        data: null,
        error: { message: "timeout" },
      }),
    });

    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });

    expect(res.ok).toBe(true);
    expect(res.canjeId).toBe(CANJE_ID_VALIDO);
    expect(res.estadisticasActualizadas).toBe(false);
    expect(res.errorEstadisticas).toBeTruthy();
  });

  it("rechaza respuesta si el backend no devuelve un UUID válido de canje", async () => {
    const { supabase } = crearMockSupabase({
      rpcCanjeHandler: () => ({ data: "respuesta-invalida", error: null }),
    });

    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });

    expect(res.ok).toBe(false);
    expect(res.error.codigo).toBe("RESPUESTA_INVALIDA");
  });
});

describe("3, 4 y 5. Errores reales de negocio del backend (token inválido, duplicado, vencido, agotado, otro comercio)", () => {
  it.each([
    ["TOKEN_INVALIDO", ERRORES_CANJE.TOKEN_INVALIDO],
    ["CUPON_YA_CANJEADO", ERRORES_CANJE.CUPON_YA_CANJEADO],
    ["CUPON_NO_DISPONIBLE", ERRORES_CANJE.CUPON_NO_DISPONIBLE],
    ["CUPON_VENCIDO", ERRORES_CANJE.CUPON_VENCIDO],
    ["CUPON_EXPIRADO", ERRORES_CANJE.CUPON_EXPIRADO],
    ["CUPON_AGOTADO", ERRORES_CANJE.CUPON_AGOTADO],
    ["CANJE_NO_AUTORIZADO", ERRORES_CANJE.CANJE_NO_AUTORIZADO],
    ["NO_AUTENTICADO", ERRORES_CANJE.NO_AUTENTICADO],
  ])("mapea el error %s del backend sin refrescar estadísticas", async (codigoBackend, mensajeEsperado) => {
    const { supabase, registros } = crearMockSupabase({
      rpcCanjeHandler: () => ({ data: null, error: { message: codigoBackend } }),
    });

    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });

    expect(res.ok).toBe(false);
    expect(res.error.codigo).toBe(codigoBackend);
    expect(res.error.mensaje).toBe(mensajeEsperado);
    expect(registros.rpcCalls).toHaveLength(1);
    expect(registros.rpcCalls[0].nombre).toBe("canjear_cupon");
  });

  it("no llama al backend si el formato del token es inválido", async () => {
    const { supabase } = crearMockSupabase();
    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: "VIEX-999999-1",
    });

    expect(res.ok).toBe(false);
    expect(res.error.codigo).toBe("CODIGO_PROMOCIONAL");
    expect(supabase.rpc).not.toHaveBeenCalled();
  });
});

describe("6. Comercio no autorizado y restricciones de propiedad M03", () => {
  it("rechaza comercios ajenos, sin propietario y con conflicto usuario_id !== auth_id", async () => {
    expect(evaluarPropiedadComercioCupones(COMERCIO_SOLO_USUARIO_ID, USER_ID).autorizado).toBe(true);
    expect(evaluarPropiedadComercioCupones(COMERCIO_AJENO, USER_ID)).toEqual({
      autorizado: false,
      motivo: "comercio_ajeno",
    });
    expect(evaluarPropiedadComercioCupones(COMERCIO_CONFLICTO, USER_ID)).toEqual({
      autorizado: false,
      motivo: "conflicto_propiedad",
    });
    expect(
      evaluarPropiedadComercioCupones(
        { id: COMERCIO_ID, usuario_id: OTRO_USER_ID, auth_id: USER_ID },
        USER_ID
      )
    ).toEqual({
      autorizado: false,
      motivo: "conflicto_propiedad",
    });

    const { supabase } = crearMockSupabase();
    for (const comercioInvalido of [
      COMERCIO_AJENO,
      COMERCIO_CONFLICTO,
      { id: COMERCIO_ID, usuario_id: null, auth_id: null },
    ]) {
      const res = await canjearCuponIndividual(supabase, {
        comercio: comercioInvalido,
        userId: USER_ID,
        tokenEntrada: TOKEN_CANJE_VALIDO,
      });
      expect(res.ok).toBe(false);
      expect(res.error.tipo).toBe("no_autorizado");
    }
    expect(supabase.rpc).not.toHaveBeenCalled();
  });

  it("filtra comercios contradictorios o ajenos al cargar comercios del usuario", async () => {
    const { supabase } = crearMockSupabase({
      comerciosResult: {
        data: [COMERCIO_PROPIO, COMERCIO_CONFLICTO, COMERCIO_AJENO],
        error: null,
      },
    });

    const res = await cargarComerciosUsuarioCupones(supabase);
    expect(res.ok).toBe(true);
    expect(res.comercios).toEqual([COMERCIO_PROPIO]);
    expect(res.comerciosOmitidosPorConflicto).toBe(1);
    expect(filtrarComerciosPropiosCupones([COMERCIO_CONFLICTO, COMERCIO_AJENO], USER_ID)).toEqual(
      []
    );
  });

  it("clasifica errores 42501 / RLS del backend como no autorizado", async () => {
    const { supabase } = crearMockSupabase({
      rpcCanjeHandler: () => ({
        data: null,
        error: { code: "42501", message: "permission denied for function canjear_cupon" },
      }),
    });

    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });

    expect(res.ok).toBe(false);
    expect(res.error.codigo).toBe("CANJE_NO_AUTORIZADO");
    expect(res.error.tipo).toBe("no_autorizado");
  });
});

describe("7. Error de conexión", () => {
  it("maneja excepciones de red sin romper el flujo ni el estado", async () => {
    const { supabase } = crearMockSupabase({
      rpcCanjeHandler: () => {
        throw new TypeError("Failed to fetch");
      },
    });

    const resCanje = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });
    expect(resCanje.ok).toBe(false);
    expect(resCanje.error.codigo).toBe("ERROR_CONEXION");
    expect(resCanje.error.tipo).toBe("conexion");

    const { supabase: sbStats } = crearMockSupabase({
      rpcStatsHandler: () => {
        throw new TypeError("NetworkError when attempting to fetch resource.");
      },
    });
    const resStats = await cargarEstadisticasComercio(sbStats, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
    });
    expect(resStats.ok).toBe(false);
    expect(resStats.error.tipo).toBe("conexion");

    const { supabase: sbAuth } = crearMockSupabase({
      authReject: new TypeError("Failed to fetch"),
    });
    const resComercios = await cargarComerciosUsuarioCupones(sbAuth);
    expect(resComercios.ok).toBe(false);
    expect(resComercios.error.tipo).toBe("conexion");

    expect(clasificarErrorCanje({ message: "fetch failed" }).tipo).toBe("conexion");
  });
});

describe("8. Prevención de solicitudes simultáneas", () => {
  it("bloquea dobles pulsaciones y escaneos concurrentes hasta finalizar el canje en curso", async () => {
    const coordinador = crearCoordinadorCanje();
    let resolverPrimera;
    const llamadaSlow = vi.fn(
      () =>
        new Promise((resolve) => {
          resolverPrimera = resolve;
        })
    );

    const p1 = coordinador.ejecutar(llamadaSlow);
    expect(coordinador.estaEnCurso()).toBe(true);

    const p2 = await coordinador.ejecutar(llamadaSlow);
    expect(p2).toEqual({
      ok: false,
      ignorado: true,
      motivo: "solicitud_en_curso",
    });
    expect(llamadaSlow).toHaveBeenCalledTimes(1);

    resolverPrimera({ ok: true });
    await expect(p1).resolves.toEqual({ ok: true });
    expect(coordinador.estaEnCurso()).toBe(false);

    // Tras error inesperado también libera la guardia
    await expect(
      coordinador.ejecutar(async () => {
        throw new Error("fallo");
      })
    ).rejects.toThrow("fallo");
    expect(coordinador.estaEnCurso()).toBe(false);

    const p3 = await coordinador.ejecutar(async () => ({ ok: true, nuevo: true }));
    expect(p3).toEqual({ ok: true, nuevo: true });
  });
});

describe("9. Actualización de estadísticas", () => {
  it("normaliza total_obtenidos y total_canjeados por cupon_id", () => {
    expect(
      normalizarEstadisticasCupones([
        { cupon_id: CUPON_ID, total_obtenidos: "9", total_canjeados: "3" },
        { cupon_id: null, total_obtenidos: 1, total_canjeados: 1 },
      ])
    ).toEqual({
      [CUPON_ID]: { obtenidos: 9, canjeados: 3 },
    });
  });

  it("carga cupones, acertijos y estadísticas para el comercio autorizado", async () => {
    const { supabase, registros } = crearMockSupabase({
      cuponesListResult: {
        data: [{ id: CUPON_ID, comercio_id: COMERCIO_ID, titulo: "2x1", activo: true }],
        error: null,
      },
      acertijosListResult: {
        data: [{ id: ACERTIJO_ID, comercio_id: COMERCIO_ID, pregunta: "¿?", activo: true }],
        error: null,
      },
      rpcStatsHandler: () => ({
        data: [{ cupon_id: CUPON_ID, total_obtenidos: 7, total_canjeados: 5 }],
        error: null,
      }),
    });

    const res = await cargarDatosCuponesComercio(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
    });

    expect(res.ok).toBe(true);
    expect(res.cupones).toHaveLength(1);
    expect(res.acertijos).toHaveLength(1);
    expect(res.estadisticas[CUPON_ID]).toEqual({ obtenidos: 7, canjeados: 5 });
    expect(registros.eqCalls).toContainEqual({
      tabla: "cupones",
      col: "comercio_id",
      val: COMERCIO_ID,
    });
    expect(registros.eqCalls).toContainEqual({
      tabla: "acertijos",
      col: "comercio_id",
      val: COMERCIO_ID,
    });
  });
});

describe("10. Compatibilidad con permisos M03 y guardas de seguridad", () => {
  it("crea cupones sin enviar usuario_id y acota actualizaciones/borrados por comercio_id", async () => {
    const cuponCreado = {
      id: CUPON_ID,
      comercio_id: COMERCIO_ID,
      titulo: "20% en café",
      codigo_qr: "VIEX-100200-1",
      acertijo_id: ACERTIJO_ID,
      activo: true,
    };
    const { supabase, registros } = crearMockSupabase({
      insertCuponResult: { data: cuponCreado, error: null },
      updateCuponResult: { data: { ...cuponCreado, activo: false }, error: null },
      insertAcertijoResult: {
        data: {
          id: ACERTIJO_ID,
          comercio_id: COMERCIO_ID,
          pregunta: "¿Qué es?",
          respuesta_correcta: "Café",
          activo: true,
        },
        error: null,
      },
      updateAcertijoResult: {
        data: {
          id: ACERTIJO_ID,
          comercio_id: COMERCIO_ID,
          pregunta: "¿Qué es?",
          respuesta_correcta: "Café",
          activo: false,
        },
        error: null,
      },
    });

    const resCrearCupon = await crearCuponComercio(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      titulo: "  20% en café  ",
      requiereAcertijo: true,
      acertijoId: ACERTIJO_ID,
      codigoQr: "VIEX-100200-1",
    });
    expect(resCrearCupon.ok).toBe(true);
    expect(registros.insertPayloads[0].rows[0]).toEqual({
      comercio_id: COMERCIO_ID,
      titulo: "20% en café",
      codigo_qr: "VIEX-100200-1",
      acertijo_id: ACERTIJO_ID,
      activo: true,
    });
    expect(registros.insertPayloads[0].rows[0]).not.toHaveProperty("usuario_id");

    const resAltCupon = await alternarEstadoCuponComercio(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      cuponId: CUPON_ID,
      estadoActual: true,
    });
    expect(resAltCupon.ok).toBe(true);
    expect(resAltCupon.cupon.activo).toBe(false);
    expect(registros.eqCalls).toContainEqual({
      tabla: "cupones",
      col: "comercio_id",
      val: COMERCIO_ID,
    });

    const resCrearAcertijo = await crearAcertijoComercio(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      pregunta: " ¿Qué es? ",
      respuestaCorrecta: " Café ",
    });
    expect(resCrearAcertijo.ok).toBe(true);

    const resAltAcertijo = await alternarEstadoAcertijoComercio(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      acertijoId: ACERTIJO_ID,
      estadoActual: true,
    });
    expect(resAltAcertijo.ok).toBe(true);
    expect(resAltAcertijo.acertijo.activo).toBe(false);
    expect(registros.eqCalls).toContainEqual({
      tabla: "acertijos",
      col: "comercio_id",
      val: COMERCIO_ID,
    });
  });

  it("maneja rechazo M03 (42501) al intentar borrar cupón recomendando desactivarlo", async () => {
    const { supabase } = crearMockSupabase({
      deleteCuponResult: {
        data: null,
        error: { code: "42501", message: "permission denied for table cupones" },
      },
    });

    const res = await borrarCuponComercio(supabase, {
      comercio: COMERCIO_PROPIO,
      userId: USER_ID,
      cuponId: CUPON_ID,
    });

    expect(res.ok).toBe(false);
    expect(res.error.tipo).toBe("no_autorizado");
    expect(res.error.mensaje).toContain("Activo/Inactivo");
  });

  it("garantiza que el módulo cliente no usa service_role, bypass por correo en la UI ni escrituras directas en tablas restringidas", () => {
    const leer = (ruta) => fs.readFileSync(path.join(process.cwd(), ruta), "utf8");
    const servicio = leer("lib/cupones-canje.js");
    const pagina = leer("app/dashboard/cupones/page.js");

    expect(fs.existsSync(path.join(process.cwd(), "components/LectorQrCanje.js"))).toBe(false);
    expect(pagina).not.toContain("LectorQrCanje");
    expect(pagina).not.toContain("viexcomercio@gmail.com");
    expect(pagina).toContain("Administrar comercio:");

    for (const codigo of [servicio, pagina]) {
      expect(codigo).not.toContain("SUPABASE_SERVICE_ROLE_KEY");
      expect(codigo).not.toContain("supabase-admin");
      expect(codigo).not.toMatch(/\.from\(\s*["']canjes_cupones["']\s*\)/);
      expect(codigo).not.toMatch(/\.from\(\s*["']usuarios_cupones["']\s*\)/);
      expect(codigo).not.toMatch(/\.rpc\(\s*["']obtener_cupon["']/);
    }

    expect(servicio).toContain('"canjear_cupon"');
    expect(servicio).toContain('"estadisticas_cupones_comercio"');
    expect(pagina).not.toMatch(/usuario_id:\s*userId/);
  });
});

describe("11. Modo administrativo efectivo en cupones tras C76", () => {
  it("carga comercios de terceros devueltos por RLS para viexcomercio@gmail.com con esAdmin: true sin aplicar .or()", async () => {
    const { supabase, registros } = crearMockSupabase({
      user: { id: USER_ID, email: "viexcomercio@gmail.com" },
      comerciosResult: { data: [COMERCIO_PROPIO, COMERCIO_AJENO], error: null },
    });

    const res = await cargarComerciosUsuarioCupones(supabase);
    expect(res.ok).toBe(true);
    expect(res.esAdmin).toBe(true);
    expect(res.comercios).toEqual([COMERCIO_PROPIO, COMERCIO_AJENO]);
    expect(registros.comerciosOrCalls).toEqual([]);
  });

  it("permite operar datos, cupones, acertijos y canje en comercio de tercero cuando esAdmin: true", async () => {
    const cuponTercero = {
      id: CUPON_ID,
      comercio_id: COMERCIO_AJENO_ID,
      titulo: "Promo tercero",
      codigo_qr: "VIEX-123",
      acertijo_id: ACERTIJO_ID,
      activo: true,
    };
    const acertijoTercero = {
      id: ACERTIJO_ID,
      comercio_id: COMERCIO_AJENO_ID,
      pregunta: "¿Qué es?",
      respuesta_correcta: "Sol",
      activo: true,
    };

    const { supabase, registros } = crearMockSupabase({
      user: { id: USER_ID, email: "viexcomercio@gmail.com" },
      cuponesListResult: { data: [cuponTercero], error: null },
      acertijosListResult: { data: [acertijoTercero], error: null },
      insertCuponResult: { data: cuponTercero, error: null },
      updateCuponResult: { data: { ...cuponTercero, activo: false }, error: null },
      deleteCuponResult: { data: { id: CUPON_ID }, error: null },
      insertAcertijoResult: { data: acertijoTercero, error: null },
      updateAcertijoResult: { data: { ...acertijoTercero, activo: false }, error: null },
    });

    const datos = await cargarDatosCuponesComercio(supabase, {
      comercio: COMERCIO_AJENO,
      userId: USER_ID,
      esAdmin: true,
    });
    expect(datos.ok).toBe(true);
    expect(datos.cupones).toEqual([cuponTercero]);

    const canje = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_AJENO,
      userId: USER_ID,
      esAdmin: true,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });
    expect(canje.ok).toBe(true);
    expect(registros.rpcCalls).toContainEqual({
      nombre: "canjear_cupon",
      params: { p_token_canje: TOKEN_CANJE_VALIDO, p_comercio_id: COMERCIO_AJENO_ID },
    });

    expect(
      (
        await crearAcertijoComercio(supabase, {
          comercio: COMERCIO_AJENO,
          userId: USER_ID,
          esAdmin: true,
          pregunta: "¿Qué es?",
          respuestaCorrecta: "Sol",
        })
      ).ok
    ).toBe(true);

    expect(
      (
        await alternarEstadoAcertijoComercio(supabase, {
          comercio: COMERCIO_AJENO,
          userId: USER_ID,
          esAdmin: true,
          acertijoId: ACERTIJO_ID,
          estadoActual: true,
        })
      ).ok
    ).toBe(true);

    expect(
      (
        await crearCuponComercio(supabase, {
          comercio: COMERCIO_AJENO,
          userId: USER_ID,
          esAdmin: true,
          titulo: "Promo tercero",
        })
      ).ok
    ).toBe(true);

    expect(
      (
        await alternarEstadoCuponComercio(supabase, {
          comercio: COMERCIO_AJENO,
          userId: USER_ID,
          esAdmin: true,
          cuponId: CUPON_ID,
          estadoActual: true,
        })
      ).ok
    ).toBe(true);

    expect(
      (
        await borrarCuponComercio(supabase, {
          comercio: COMERCIO_AJENO,
          userId: USER_ID,
          esAdmin: true,
          cuponId: CUPON_ID,
        })
      ).ok
    ).toBe(true);
  });

  it("respeta rechazos RLS (42501 / CANJE_NO_AUTORIZADO) incluso cuando esAdmin: true", async () => {
    const { supabase } = crearMockSupabase({
      user: { id: USER_ID, email: "viexcomercio@gmail.com" },
      rpcCanjeHandler: () => ({
        data: null,
        error: { code: "42501", message: "permission denied for function canjear_cupon" },
      }),
    });

    const res = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_AJENO,
      userId: USER_ID,
      esAdmin: true,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });

    expect(res.ok).toBe(false);
    expect(res.error.codigo).toBe("CANJE_NO_AUTORIZADO");
  });

  it("conserva filtro .or() y rechazo M03 estricto para usuarios comerciales normales", async () => {
    const { supabase, registros } = crearMockSupabase({
      user: { id: USER_ID, email: "comercio@viex.mx" },
      comerciosResult: { data: [COMERCIO_PROPIO, COMERCIO_AJENO, COMERCIO_CONFLICTO], error: null },
    });

    const resCarga = await cargarComerciosUsuarioCupones(supabase);
    expect(resCarga.ok).toBe(true);
    expect(resCarga.esAdmin).toBe(false);
    expect(resCarga.comercios).toEqual([COMERCIO_PROPIO]);
    expect(registros.comerciosOrCalls).toEqual([`usuario_id.eq.${USER_ID},auth_id.eq.${USER_ID}`]);

    const resAjeno = await canjearCuponIndividual(supabase, {
      comercio: COMERCIO_AJENO,
      userId: USER_ID,
      esAdmin: false,
      tokenEntrada: TOKEN_CANJE_VALIDO,
    });
    expect(resAjeno.ok).toBe(false);
    expect(resAjeno.error.tipo).toBe("no_autorizado");
  });
});
