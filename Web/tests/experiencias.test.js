import { describe, it, expect, vi } from "vitest";
import fs from "node:fs";
import path from "node:path";
import {
  EXPERIENCIA_LIMITES,
  evaluarPropiedadComercioExperiencias,
  filtrarComerciosPropiosExperiencias,
  validarCostoEstimado,
  validarDatosExperiencia,
  esExperienciaGratuita,
  formatearCostoExperiencia,
  obtenerEstadoExperiencia,
  clasificarErrorExperiencias,
  cargarComerciosUsuarioExperiencias,
  listarExperienciasComercio,
  crearExperiencia,
  editarExperiencia,
  publicarExperiencia,
  desactivarExperiencia,
} from "../lib/experiencias";

const USER_ID = "11111111-1111-4111-8111-111111111111";
const OTRO_USER_ID = "22222222-2222-4222-8222-222222222222";
const COMERCIO_PROPIO_ID = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const COMERCIO_AJENO_ID = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const EXPERIENCIA_ID = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";

const COMERCIO_VIGENTE = {
  id: COMERCIO_PROPIO_ID,
  nombre: "Café Central Torreón",
  activo: true,
  usuario_id: USER_ID,
  auth_id: null,
  afiliacion_inicio_at: "2026-11-01T00:00:00Z",
  afiliacion_vigente_hasta: "2026-12-31T00:00:00Z",
};

const COMERCIO_AFILIACION_VENCIDA = {
  id: COMERCIO_PROPIO_ID,
  nombre: "Café Central Torreón",
  activo: true,
  usuario_id: USER_ID,
  auth_id: USER_ID,
  afiliacion_inicio_at: "2025-01-01T00:00:00Z",
  afiliacion_vigente_hasta: "2025-02-01T00:00:00Z",
};

const COMERCIO_AJENO = {
  id: COMERCIO_AJENO_ID,
  nombre: "Otro Negocio",
  activo: true,
  usuario_id: OTRO_USER_ID,
  auth_id: null,
};

const COMERCIO_CONFLICTO = {
  id: COMERCIO_PROPIO_ID,
  nombre: "Negocio con conflicto",
  activo: true,
  usuario_id: USER_ID,
  auth_id: OTRO_USER_ID,
};

function crearMockSupabase({
  user = { id: USER_ID, email: "dueno@comercio.mx" },
  authError = null,
  comerciosResult = { data: [COMERCIO_VIGENTE], error: null },
  listResult = { data: [], error: null },
  insertResult = { data: null, error: null },
  updateResult = { data: null, error: null },
} = {}) {
  const registros = {
    tablas: [],
    eqCalls: [],
    insertPayloads: [],
    updatePayloads: [],
  };

  const construirBuilderComercios = () => {
    const builder = {
      select: vi.fn(() => builder),
      eq: vi.fn((col, val) => {
        registros.eqCalls.push({ tabla: "comercios", col, val });
        return builder;
      }),
      order: vi.fn(async () => comerciosResult),
    };
    return builder;
  };

  const construirBuilderExperiencias = () => {
    let modo = "select";
    const builder = {
      select: vi.fn(() => builder),
      insert: vi.fn((rows) => {
        modo = "insert";
        registros.insertPayloads.push(rows);
        return builder;
      }),
      update: vi.fn((changes) => {
        modo = "update";
        registros.updatePayloads.push(changes);
        return builder;
      }),
      eq: vi.fn((col, val) => {
        registros.eqCalls.push({ tabla: "experiencias", col, val });
        return builder;
      }),
      order: vi.fn(async () => listResult),
      single: vi.fn(async () => (modo === "insert" ? insertResult : updateResult)),
      maybeSingle: vi.fn(async () => updateResult),
    };
    return builder;
  };

  const supabase = {
    auth: {
      getUser: vi.fn(async () => ({ data: { user }, error: authError })),
    },
    from: vi.fn((tabla) => {
      registros.tablas.push(tabla);
      if (tabla === "comercios") return construirBuilderComercios();
      if (tabla === "experiencias") return construirBuilderExperiencias();
      throw new Error(`Tabla inesperada en mock: ${tabla}`);
    }),
  };

  return { supabase, registros };
}

describe("validación de costos (numeric(10,2), no negativo, MXN)", () => {
  it("acepta costo 0 y lo representa como experiencia gratuita", () => {
    for (const entrada of [0, "0", "0.0", "0.00", " 0.00 "]) {
      const res = validarCostoEstimado(entrada);
      expect(res.valido).toBe(true);
      expect(res.valor).toBe(0);
      expect(res.esGratuita).toBe(true);
    }

    expect(esExperienciaGratuita(0)).toBe(true);
    expect(esExperienciaGratuita("0.00")).toBe(true);
    expect(esExperienciaGratuita(10)).toBe(false);
    expect(formatearCostoExperiencia(0)).toBe("Gratuita");
    expect(formatearCostoExperiencia("0.00")).toBe("Gratuita");
  });

  it("acepta montos positivos válidos hasta numeric(10,2) y los formatea en MXN", () => {
    expect(validarCostoEstimado("250")).toEqual({
      valido: true,
      valor: 250,
      esGratuita: false,
    });
    expect(validarCostoEstimado("199.95")).toEqual({
      valido: true,
      valor: 199.95,
      esGratuita: false,
    });
    expect(validarCostoEstimado(99999999.99)).toEqual({
      valido: true,
      valor: 99999999.99,
      esGratuita: false,
    });
    expect(formatearCostoExperiencia(250)).toContain("250.00");
    expect(formatearCostoExperiencia(250)).toContain("MXN");
  });

  it("rechaza costos negativos, más de 2 decimales, desbordamiento y texto inválido", () => {
    expect(validarCostoEstimado(-1).valido).toBe(false);
    expect(validarCostoEstimado(-0.01).valido).toBe(false);
    expect(validarCostoEstimado("-5").valido).toBe(false);
    expect(validarCostoEstimado("-0").valido).toBe(false);

    expect(validarCostoEstimado("12.345").valido).toBe(false);
    expect(validarCostoEstimado(12.345).valido).toBe(false);

    expect(validarCostoEstimado("100000000").valido).toBe(false);
    expect(validarCostoEstimado("100000000.00").valido).toBe(false);
    expect(validarCostoEstimado(100000000).valido).toBe(false);

    expect(validarCostoEstimado("").valido).toBe(false);
    expect(validarCostoEstimado("   ").valido).toBe(false);
    expect(validarCostoEstimado(null).valido).toBe(false);
    expect(validarCostoEstimado(undefined).valido).toBe(false);
    expect(validarCostoEstimado(Number.NaN).valido).toBe(false);
    expect(validarCostoEstimado(Number.POSITIVE_INFINITY).valido).toBe(false);
    expect(validarCostoEstimado("$100").valido).toBe(false);
    expect(validarCostoEstimado("100,50").valido).toBe(false);
    expect(validarCostoEstimado("gratis").valido).toBe(false);
    expect(validarCostoEstimado("1e4").valido).toBe(false);
  });
});

describe("validación de campos SQL y estado borrador/publicada", () => {
  it("valida límites de título (1..150) y descripción (1..2000)", () => {
    const valido = validarDatosExperiencia({
      titulo: "  Cata de café  ",
      descripcion: "  Recorrido guiado con degustación.  ",
      costo_estimado: "180.50",
    });
    expect(valido.valido).toBe(true);
    expect(valido.datos).toEqual({
      titulo: "Cata de café",
      descripcion: "Recorrido guiado con degustación.",
      costo_estimado: 180.5,
    });

    expect(
      validarDatosExperiencia({
        titulo: "   ",
        descripcion: "Válida",
        costo_estimado: "0",
      }).valido
    ).toBe(false);

    expect(
      validarDatosExperiencia({
        titulo: "a".repeat(EXPERIENCIA_LIMITES.tituloMax + 1),
        descripcion: "Válida",
        costo_estimado: "0",
      }).valido
    ).toBe(false);

    expect(
      validarDatosExperiencia({
        titulo: "Válido",
        descripcion: "",
        costo_estimado: "0",
      }).valido
    ).toBe(false);

    expect(
      validarDatosExperiencia({
        titulo: "Válido",
        descripcion: "b".repeat(EXPERIENCIA_LIMITES.descripcionMax + 1),
        costo_estimado: "0",
      }).valido
    ).toBe(false);
  });

  it("diferencia experiencias publicadas de borradores", () => {
    expect(obtenerEstadoExperiencia({ activo: false })).toEqual({
      codigo: "borrador",
      etiqueta: "Borrador",
      publicada: false,
      borrador: true,
    });
    expect(obtenerEstadoExperiencia({ activo: true })).toEqual({
      codigo: "publicada",
      etiqueta: "Publicada",
      publicada: true,
      borrador: false,
    });
  });
});

describe("propiedad comercial (usuario_id y protección contra conflicto)", () => {
  it("autoriza comercio propio con usuario_id coincidente y sin conflicto", () => {
    expect(evaluarPropiedadComercioExperiencias(COMERCIO_VIGENTE, USER_ID).autorizado).toBe(true);
    expect(
      evaluarPropiedadComercioExperiencias(COMERCIO_AFILIACION_VENCIDA, USER_ID).autorizado
    ).toBe(true);
  });

  it("permite administrar experiencias aunque la afiliación esté vencida o el comercio esté inactivo", () => {
    const vencidoEInactivo = {
      ...COMERCIO_AFILIACION_VENCIDA,
      activo: false,
      afiliacion_vigente_hasta: "2024-01-01T00:00:00Z",
    };
    expect(evaluarPropiedadComercioExperiencias(vencidoEInactivo, USER_ID).autorizado).toBe(true);
  });

  it("rechaza comercios ajenos, sin propietario, sin usuario_id o con conflicto auth_id vs usuario_id", () => {
    expect(evaluarPropiedadComercioExperiencias(COMERCIO_AJENO, USER_ID)).toEqual({
      autorizado: false,
      motivo: "comercio_ajeno",
    });
    expect(evaluarPropiedadComercioExperiencias(COMERCIO_CONFLICTO, USER_ID)).toEqual({
      autorizado: false,
      motivo: "conflicto_propiedad",
    });
    expect(
      evaluarPropiedadComercioExperiencias(
        { id: COMERCIO_PROPIO_ID, usuario_id: null, auth_id: USER_ID },
        USER_ID
      )
    ).toEqual({
      autorizado: false,
      motivo: "sin_usuario_id",
    });
    expect(
      evaluarPropiedadComercioExperiencias(
        { id: COMERCIO_PROPIO_ID, usuario_id: null, auth_id: null },
        USER_ID
      )
    ).toEqual({
      autorizado: false,
      motivo: "sin_propietario",
    });
  });

  it("filtra únicamente comercios propios autorizados al cargar sesión", async () => {
    const { supabase, registros } = crearMockSupabase({
      comerciosResult: {
        data: [COMERCIO_VIGENTE, COMERCIO_CONFLICTO, COMERCIO_AJENO],
        error: null,
      },
    });

    const resultado = await cargarComerciosUsuarioExperiencias(supabase);
    expect(resultado.ok).toBe(true);
    expect(resultado.comercios).toHaveLength(1);
    expect(resultado.comercios[0].id).toBe(COMERCIO_PROPIO_ID);
    expect(registros.eqCalls).toContainEqual({
      tabla: "comercios",
      col: "usuario_id",
      val: USER_ID,
    });
    expect(filtrarComerciosPropiosExperiencias([COMERCIO_CONFLICTO, COMERCIO_AJENO], USER_ID)).toEqual(
      []
    );
  });
});

describe("operaciones de listado, creación, edición, publicación y desactivación", () => {
  it("lista experiencias del comercio propio incluso con afiliación vencida", async () => {
    const fila = {
      id: EXPERIENCIA_ID,
      comercio_id: COMERCIO_PROPIO_ID,
      titulo: "Tour nocturno",
      descripcion: "Recorrido guiado",
      costo_estimado: "0.00",
      activo: false,
      created_at: "2026-11-20T12:00:00Z",
    };
    const { supabase } = crearMockSupabase({
      listResult: { data: [fila], error: null },
    });

    const res = await listarExperienciasComercio(supabase, {
      comercio: COMERCIO_AFILIACION_VENCIDA,
      userId: USER_ID,
    });

    expect(res.ok).toBe(true);
    expect(res.experiencias).toHaveLength(1);
    expect(res.experiencias[0].costo_estimado).toBe(0);
    expect(res.experiencias[0].activo).toBe(false);
  });

  it("crea una experiencia en borrador (activo: false) incluso con afiliación vencida y costo gratuito", async () => {
    const creada = {
      id: EXPERIENCIA_ID,
      comercio_id: COMERCIO_PROPIO_ID,
      titulo: "Degustación gratuita",
      descripcion: "Prueba de tres orígenes regionales.",
      costo_estimado: 0,
      activo: false,
      created_at: "2026-11-29T18:00:00Z",
    };
    const { supabase, registros } = crearMockSupabase({
      insertResult: { data: creada, error: null },
    });

    const res = await crearExperiencia(supabase, {
      comercio: COMERCIO_AFILIACION_VENCIDA,
      userId: USER_ID,
      titulo: "  Degustación gratuita  ",
      descripcion: "  Prueba de tres orígenes regionales.  ",
      costo_estimado: "0",
    });

    expect(res.ok).toBe(true);
    expect(res.experiencia.activo).toBe(false);
    expect(res.experiencia.costo_estimado).toBe(0);
    expect(registros.insertPayloads).toEqual([
      [
        {
          comercio_id: COMERCIO_PROPIO_ID,
          titulo: "Degustación gratuita",
          descripcion: "Prueba de tres orígenes regionales.",
          costo_estimado: 0,
          activo: false,
        },
      ],
    ]);
  });

  it("edita título, descripción y costo estimado sin alterar activo ni comercio_id", async () => {
    const actualizada = {
      id: EXPERIENCIA_ID,
      comercio_id: COMERCIO_PROPIO_ID,
      titulo: "Cata premium",
      descripcion: "Incluye maridaje artesanal.",
      costo_estimado: 320.5,
      activo: false,
      created_at: "2026-11-29T18:00:00Z",
    };
    const { supabase, registros } = crearMockSupabase({
      updateResult: { data: actualizada, error: null },
    });

    const res = await editarExperiencia(supabase, {
      comercio: COMERCIO_AFILIACION_VENCIDA,
      userId: USER_ID,
      experienciaId: EXPERIENCIA_ID,
      titulo: "Cata premium",
      descripcion: "Incluye maridaje artesanal.",
      costo_estimado: "320.50",
    });

    expect(res.ok).toBe(true);
    expect(res.experiencia.costo_estimado).toBe(320.5);
    expect(registros.updatePayloads).toEqual([
      {
        titulo: "Cata premium",
        descripcion: "Incluye maridaje artesanal.",
        costo_estimado: 320.5,
      },
    ]);
    expect(registros.eqCalls).toContainEqual({
      tabla: "experiencias",
      col: "id",
      val: EXPERIENCIA_ID,
    });
    expect(registros.eqCalls).toContainEqual({
      tabla: "experiencias",
      col: "comercio_id",
      val: COMERCIO_PROPIO_ID,
    });
  });

  it("publica una experiencia cambiando activo a true", async () => {
    const publicada = {
      id: EXPERIENCIA_ID,
      comercio_id: COMERCIO_PROPIO_ID,
      titulo: "Cata premium",
      descripcion: "Incluye maridaje artesanal.",
      costo_estimado: 320.5,
      activo: true,
      created_at: "2026-11-29T18:00:00Z",
    };
    const { supabase, registros } = crearMockSupabase({
      updateResult: { data: publicada, error: null },
    });

    const res = await publicarExperiencia(supabase, {
      comercio: COMERCIO_AFILIACION_VENCIDA,
      userId: USER_ID,
      experienciaId: EXPERIENCIA_ID,
    });

    expect(res.ok).toBe(true);
    expect(res.experiencia.activo).toBe(true);
    expect(registros.updatePayloads).toEqual([{ activo: true }]);
  });

  it("desactiva una experiencia cambiando activo a false sin eliminación física", async () => {
    const desactivada = {
      id: EXPERIENCIA_ID,
      comercio_id: COMERCIO_PROPIO_ID,
      titulo: "Cata premium",
      descripcion: "Incluye maridaje artesanal.",
      costo_estimado: 320.5,
      activo: false,
      created_at: "2026-11-29T18:00:00Z",
    };
    const { supabase, registros } = crearMockSupabase({
      updateResult: { data: desactivada, error: null },
    });

    const res = await desactivarExperiencia(supabase, {
      comercio: COMERCIO_AFILIACION_VENCIDA,
      userId: USER_ID,
      experienciaId: EXPERIENCIA_ID,
    });

    expect(res.ok).toBe(true);
    expect(res.experiencia.activo).toBe(false);
    expect(registros.updatePayloads).toEqual([{ activo: false }]);
  });

  it("bloquea listar, crear, editar, publicar y desactivar en comercios ajenos o con conflicto", async () => {
    const { supabase } = crearMockSupabase();

    for (const comercioInvalido of [COMERCIO_AJENO, COMERCIO_CONFLICTO]) {
      const rList = await listarExperienciasComercio(supabase, {
        comercio: comercioInvalido,
        userId: USER_ID,
      });
      expect(rList.ok).toBe(false);
      expect(rList.error.esErrorAutorizacion).toBe(true);

      const rCrear = await crearExperiencia(supabase, {
        comercio: comercioInvalido,
        userId: USER_ID,
        titulo: "Intento ajeno",
        descripcion: "No debería enviarse",
        costo_estimado: "0",
      });
      expect(rCrear.ok).toBe(false);
      expect(rCrear.error.esErrorAutorizacion).toBe(true);

      const rEditar = await editarExperiencia(supabase, {
        comercio: comercioInvalido,
        userId: USER_ID,
        experienciaId: EXPERIENCIA_ID,
        titulo: "Intento ajeno",
        descripcion: "No debería enviarse",
        costo_estimado: "100",
      });
      expect(rEditar.ok).toBe(false);
      expect(rEditar.error.esErrorAutorizacion).toBe(true);

      const rPub = await publicarExperiencia(supabase, {
        comercio: comercioInvalido,
        userId: USER_ID,
        experienciaId: EXPERIENCIA_ID,
      });
      expect(rPub.ok).toBe(false);
      expect(rPub.error.esErrorAutorizacion).toBe(true);

      const rDes = await desactivarExperiencia(supabase, {
        comercio: comercioInvalido,
        userId: USER_ID,
        experienciaId: EXPERIENCIA_ID,
      });
      expect(rDes.ok).toBe(false);
      expect(rDes.error.esErrorAutorizacion).toBe(true);
    }

    expect(supabase.from).not.toHaveBeenCalled();
  });
});

describe("manejo de errores de autorización, RLS, sesión y SQL", () => {
  it("maneja correctamente 42501 cuando los permisos de escritura siguen restringidos", async () => {
    const errorPermiso = {
      code: "42501",
      message: "permission denied for table experiencias",
    };

    const { supabase: sbCrear } = crearMockSupabase({
      insertResult: { data: null, error: errorPermiso },
    });
    const resCrear = await crearExperiencia(sbCrear, {
      comercio: COMERCIO_VIGENTE,
      userId: USER_ID,
      titulo: "Experiencia de prueba",
      descripcion: "Descripción válida",
      costo_estimado: "120",
    });
    expect(resCrear.ok).toBe(false);
    expect(resCrear.error.tipo).toBe("permisos_escritura_pendientes");
    expect(resCrear.error.esErrorAutorizacion).toBe(true);
    expect(resCrear.error.mensaje).toContain("restringidos");

    const { supabase: sbPub } = crearMockSupabase({
      updateResult: { data: null, error: errorPermiso },
    });
    const resPub = await publicarExperiencia(sbPub, {
      comercio: COMERCIO_VIGENTE,
      userId: USER_ID,
      experienciaId: EXPERIENCIA_ID,
    });
    expect(resPub.ok).toBe(false);
    expect(resPub.error.tipo).toBe("permisos_escritura_pendientes");
  });

  it("distingue rechazo RLS, sesión expirada, registro no afectado y validación SQL", async () => {
    expect(
      clasificarErrorExperiencias(
        {
          code: "42501",
          message: 'new row violates row-level security policy for table "experiencias"',
        },
        "crear"
      ).tipo
    ).toBe("rls_denegado");

    expect(
      clasificarErrorExperiencias({ code: "PGRST301", message: "JWT expired" }, "editar").tipo
    ).toBe("no_autenticado");

    expect(
      clasificarErrorExperiencias(
        { code: "23514", message: "new row violates check constraint" },
        "crear"
      ).tipo
    ).toBe("validacion_sql");

    // Cuando UPDATE no afecta ninguna fila (p. ej. comercio distinto o bloqueado por RLS USING)
    const { supabase } = crearMockSupabase({
      updateResult: { data: null, error: null },
    });
    const resEditar = await editarExperiencia(supabase, {
      comercio: COMERCIO_VIGENTE,
      userId: USER_ID,
      experienciaId: EXPERIENCIA_ID,
      titulo: "Título",
      descripcion: "Descripción",
      costo_estimado: "50",
    });
    expect(resEditar.ok).toBe(false);
    expect(resEditar.error.tipo).toBe("no_encontrado");
    expect(resEditar.error.esErrorAutorizacion).toBe(true);
  });

  it("reporta error de autenticación si no hay sesión activa", async () => {
    const { supabase } = crearMockSupabase({ user: null, authError: null });
    const res = await cargarComerciosUsuarioExperiencias(supabase);
    expect(res.ok).toBe(false);
    expect(res.error.tipo).toBe("no_autenticado");
  });
});

describe("guardas de seguridad y alcance del módulo de experiencias", () => {
  const leer = (ruta) => fs.readFileSync(path.join(process.cwd(), ruta), "utf8");

  it("no introduce service_role, eliminación física ni bypass por correo en el navegador", () => {
    const servicio = leer("lib/experiencias.js");
    const pagina = leer("app/dashboard/experiencias/page.js");

    for (const codigo of [servicio, pagina]) {
      expect(codigo).not.toContain("SUPABASE_SERVICE_ROLE_KEY");
      expect(codigo).not.toContain("supabase-admin");
      expect(codigo).not.toContain("viexcomercio@gmail.com");
      expect(codigo).not.toMatch(/\.delete\s*\(/);
    }
  });

  it("conecta el enlace de Experiencias en el Sidebar conservando la navegación existente", () => {
    const sidebar = leer("components/Sidebar.js");
    expect(sidebar).toContain('href: "/dashboard/experiencias"');
    expect(sidebar).toContain('href: "/dashboard"');
    expect(sidebar).toContain('href: "/dashboard/cupones"');
    expect(sidebar).toContain('href: "/dashboard/pagos"');
    expect(sidebar).toContain('href: "/dashboard/perfil"');
  });
});
