import PagosClient from "./PagosClient";
import { obtenerTarifaAfiliacionPublica } from "../../../lib/afiliacion-config";

export const dynamic = "force-dynamic";

export default async function PagosPage({ searchParams }) {
  const params = await searchParams;
  const tarifaMensual = obtenerTarifaAfiliacionPublica();
  return <PagosClient searchParams={params} tarifaMensual={tarifaMensual} />;
}
