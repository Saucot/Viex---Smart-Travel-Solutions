import PagosClient from "./PagosClient";

export default async function PagosPage({ searchParams }) {
  const params = await searchParams;
  return <PagosClient searchParams={params} />;
}